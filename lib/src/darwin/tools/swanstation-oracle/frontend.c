// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors
//
// A headless libretro frontend that runs SwanStation — built unmodified, its source never read — and
// records what any frontend can see: guest RAM and VRAM after each frame, as the frame records of
// iStation's trace format (lib/documentation/reference/darwin/trace-formats.md). Written only against
// libretro's public API (libretro.h from libretro-common, MIT). Every option key the core declares or
// asks for is logged; two GPU options are answered so VRAM is the hardware's (fixedAnswers), an option
// offering "Interpreter" or "Software" is answered with it, a memory card option with "None", every
// other option with its default — never with OpenBIOS. No controller is plugged in, as on the Swift
// console it is compared with. When the core asks for a file name ending in .bin (its BIOS choices),
// the user's BIOS is linked into the system folder under that name.
//
// No memory id exposes VRAM (RETRO_MEMORY_VIDEO_RAM is 0 bytes), so it is read from the core's
// serialized state (retro_serialize) at an offset found by calibration: only that 1 MB is read, no
// other byte of the state.
//
//   oracle <core.dylib> --bios <file> [--exe <file>] [--frames <n>] [--frame-trace <out>] [--log <out>]
//          [--ram-dump <out>]    guest RAM's 2 MB after the last frame, to find what a checksum can't say
//          [--vram-dump <out>]   VRAM's 1 MB after the last frame, as the frame record checksums it
//   oracle <core.dylib> --calibrate <out> [--log <out>]
//          runs a program built here, which draws a known pattern, for a frame, and writes where VRAM
//          sits in the state, the state's size and the core's path to <out>. build.sh writes
//          .build/vram-calibration, which every other run reads from beside the oracle and refuses to
//          start without, or with another core than the one calibrated.
//
// The BIOS is the user's own dump: it is linked into a temporary system folder, never copied.

#include <dirent.h>
#include <dlfcn.h>
#include <limits.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>
#include <libgen.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif
#include "libretro.h"

static FILE *logFile;
static char systemDirectory[PATH_MAX];
static char biosPath[PATH_MAX];
static bool supportsNoGame;

/// The links made in the system folder, for a signal handler to remove without allocating.
static char links[16][PATH_MAX];
static int linkCount;
static void remember(const char *link) {
    if (linkCount < 16) snprintf(links[linkCount++], PATH_MAX, "%s", link);
}

#define MAX_OPTIONS 512
static struct { char key[128]; char value[128]; } options[MAX_OPTIONS];
static int optionCount;

/// The two options answered for VRAM, whatever the general rule would choose (2026-11-29).
static const struct { const char *key, *value, *why; } fixedAnswers[] = {
    { "swanstation_GPU_UseThread", "false", "VRAM drawn on the emulation's thread, complete at each frame's end" },
    { "swanstation_GPU_DisableInterlacing", "false", "an interlaced mode drawn field by field, as the hardware does" },
};
#define FIXED_ANSWERS (sizeof fixedAnswers / sizeof fixedAnswers[0])
static bool fixedAnswered[FIXED_ANSWERS];

/// VRAM as the trace format checksums it: 1024 × 512 halfwords, each as its 2 little-endian bytes, row
/// by row from (0, 0) — as the core's state holds it.
#define VRAM_WIDTH 1024
#define VRAM_HEIGHT 512
#define VRAM_BYTES ((size_t)VRAM_WIDTH * VRAM_HEIGHT * 2)

static void note(const char *format, ...) {
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    if (logFile) {
        va_start(args, format);
        vfprintf(logFile, format, args);
        va_end(args);
    }
}

static void coreLog(enum retro_log_level level, const char *format, ...) {
    static const char *levels[] = { "debug", "info", "warn", "error" };
    char message[4096];
    va_list args;
    va_start(args, format);
    vsnprintf(message, sizeof message, format, args);
    va_end(args);
    note("[core %s] %s%s", level <= RETRO_LOG_ERROR ? levels[level] : "?", message,
         message[0] && message[strlen(message) - 1] == '\n' ? "" : "\n");
}

/// A legacy option definition, "Description; first|second|…": its default is the first value; a
/// value spelled "Interpreter" or "Software" wins over it, and so does "None" for a memory card, as the
/// Swift console has none; OpenBIOS is never chosen.
static void declare(const char *key, const char *definition) {
    if (optionCount == MAX_OPTIONS) return;
    const char *values = strstr(definition, "; ");
    values = values ? values + 2 : definition;
    char chosen[128] = "";
    const char *cursor = values;
    bool first = true;
    bool memoryCard = strcasestr(key, "MemoryCard") != NULL;
    int fixed = -1;
    for (int i = 0; i < (int)FIXED_ANSWERS; i++) {
        if (strcmp(key, fixedAnswers[i].key) == 0) fixed = i;
    }
    bool fixedOffered = false;
    while (*cursor) {
        const char *bar = strchr(cursor, '|');
        size_t length = bar ? (size_t)(bar - cursor) : strlen(cursor);
        char value[128];
        snprintf(value, sizeof value, "%.*s", (int)length, cursor);
        bool openBIOS = strcasestr(value, "openbios") != NULL;
        bool preferred = strcasecmp(value, "Interpreter") == 0 || strcasecmp(value, "Software") == 0 ||
                         (memoryCard && strcasecmp(value, "None") == 0);
        if ((first || !chosen[0] || preferred) && !openBIOS) {
            snprintf(chosen, sizeof chosen, "%s", value);
        }
        if (fixed >= 0 && strcmp(value, fixedAnswers[fixed].value) == 0) fixedOffered = true;
        if (!openBIOS) first = false;
        if (!bar) break;
        cursor = bar + 1;
    }
    if (fixed >= 0) {
        // An answer the core no longer offers would leave VRAM drawn some other way: stop, loudly.
        if (!fixedOffered) {
            note("[option] %s no longer offers %s (declared: %s): VRAM can't be recorded as the hardware's\n",
                 key, fixedAnswers[fixed].value, definition);
            exit(1);
        }
        snprintf(chosen, sizeof chosen, "%s", fixedAnswers[fixed].value);
        fixedAnswered[fixed] = true;
        note("[option] %s = %s  (iStation's answer for VRAM: %s; declared: %s)\n", key, chosen,
             fixedAnswers[fixed].why, definition);
    } else {
        note("[option] %s = %s  (declared: %s)\n", key, chosen, definition);
    }
    snprintf(options[optionCount].key, sizeof options[optionCount].key, "%s", key);
    snprintf(options[optionCount].value, sizeof options[optionCount].value, "%s", chosen);
    optionCount++;
}

static bool environment(unsigned command, void *data) {
    switch (command & ~(RETRO_ENVIRONMENT_EXPERIMENTAL | RETRO_ENVIRONMENT_PRIVATE)) {
    case RETRO_ENVIRONMENT_GET_CAN_DUPE:
        *(bool *)data = true;
        return true;
    case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:
        return true;
    case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
    case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
        *(const char **)data = systemDirectory;
        return true;
    case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
        ((struct retro_log_callback *)data)->log = coreLog;
        return true;
    case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
        *(unsigned *)data = 0; // legacy SET_VARIABLES: each definition names its values
        return true;
    case RETRO_ENVIRONMENT_SET_VARIABLES:
        for (const struct retro_variable *variable = data; variable && variable->key; variable++) {
            declare(variable->key, variable->value);
        }
        return true;
    case RETRO_ENVIRONMENT_GET_VARIABLE: {
        struct retro_variable *variable = data;
        if (!variable) return true; // a probe: variables are supported
        variable->value = NULL;
        for (int i = 0; i < optionCount; i++) {
            if (strcmp(options[i].key, variable->key) == 0) variable->value = options[i].value;
        }
        note("[option asked] %s -> %s\n", variable->key, variable->value ? variable->value : "(unknown)");
        // A BIOS file name: the user's BIOS answers to it.
        size_t length = variable->value ? strlen(variable->value) : 0;
        if (length > 4 && strcasecmp(variable->value + length - 4, ".bin") == 0 && !strchr(variable->value, '/')) {
            char link[PATH_MAX];
            snprintf(link, sizeof link, "%s/%s", systemDirectory, variable->value);
            if (symlink(biosPath, link) == 0) {
                remember(link);
                note("[bios] linked as %s\n", variable->value);
            }
        }
        return true; // libretro.h: an unknown key answers true, its value left NULL
    }
    case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
        *(bool *)data = false;
        return true;
    case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME:
        supportsNoGame = *(const bool *)data;
        return true;
    default:
        note("[environment] %u not handled\n", command);
        return false;
    }
}

static void videoRefresh(const void *data, unsigned width, unsigned height, size_t pitch) {}
static void audioSample(int16_t left, int16_t right) {}
static size_t audioSampleBatch(const int16_t *data, size_t frames) { return frames; }
static void inputPoll(void) {}
static int16_t inputState(unsigned port, unsigned device, unsigned index, unsigned id) { return 0; }

static void put(FILE *file, uint64_t value, int bytes) {
    for (int i = 0; i < bytes; i++) fputc((int)((value >> (8 * i)) & 0xFF), file);
}

static uint64_t fnv1a64(const uint8_t *bytes, size_t count) {
    uint64_t hash = 0xCBF29CE484222325ULL;
    for (size_t i = 0; i < count; i++) hash = (hash ^ bytes[i]) * 0x00000100000001B3ULL;
    return hash;
}

// The calibration: a 512 KB image of R3000A code built here, never Sony's. From the reset vector it
// writes SR (BEV only, as at reset: ProjectPSX drops every store until SR says the cache isn't
// isolated), then through GP0 fills 64 × 64 at (128, 64) with 0x02F83018 — 15-bit 0x7CC3 — and uploads
// a 4 × 2 block at (512, 256), then jumps to itself. The state is searched for that pattern.
#define BIOS_BYTES 0x80000
#define FILL_COLOUR 0x7CC3
static const uint32_t calibrationGP0[] = {
    0x02F83018, 0x00400080, 0x00400040,             // fill: colour, (128, 64), 64 × 64
    0xA0000000, 0x01000200, 0x00020004,             // upload: (512, 256), 4 × 2
    0x11112222, 0x33334444, 0x55556666, 0x77778888, // its pixels, two to a word, low halfword first
};
static const uint16_t calibrationUpload[2][4] = {
    { 0x2222, 0x1111, 0x4444, 0x3333 },
    { 0x6666, 0x5555, 0x8888, 0x7777 },
};

static void buildCalibrationImage(uint8_t *image) {
    uint32_t code[64];
    int count = 0;
    code[count++] = 0x3C090040; // lui t1, 0x0040
    code[count++] = 0x40896000; // mtc0 t1, SR
    code[count++] = 0x3C08BF80; // lui t0, 0xBF80
    for (size_t i = 0; i < sizeof calibrationGP0 / sizeof calibrationGP0[0]; i++) {
        code[count++] = 0x3C090000 | calibrationGP0[i] >> 16;    // lui t1, high
        code[count++] = 0x35290000 | (calibrationGP0[i] & 0xFFFF); // ori t1, t1, low
        code[count++] = 0xAD091810;                              // sw t1, 0x1810(t0): GP0
    }
    uint32_t here = 0xBFC00000 + 4 * (uint32_t)count;
    code[count++] = 0x08000000 | ((here >> 2) & 0x03FFFFFF); // j here
    code[count++] = 0;                                       // nop
    memset(image, 0, BIOS_BYTES);
    for (int i = 0; i < count; i++) {
        for (int b = 0; b < 4; b++) image[4 * i + b] = (uint8_t)(code[i] >> (8 * b));
    }
}

static uint16_t pixel(const uint8_t *vram, int x, int y) {
    size_t at = ((size_t)y * VRAM_WIDTH + (size_t)x) * 2;
    return (uint16_t)(vram[at] | vram[at + 1] << 8);
}

/// Whether the 1 MB at `vram` holds exactly the calibration's pattern: the upload's two rows, the second
/// 2048 bytes after the first, and the fill's 64 rows, with no fill colour just outside it.
static bool holdsCalibration(const uint8_t *vram) {
    for (int row = 0; row < 2; row++) {
        for (int i = 0; i < 4; i++) {
            if (pixel(vram, 512 + i, 256 + row) != calibrationUpload[row][i]) return false;
        }
    }
    for (int y = 64; y < 128; y++) {
        for (int x = 128; x < 192; x++) {
            if (pixel(vram, x, y) != FILL_COLOUR) return false;
        }
        if (pixel(vram, 127, y) == FILL_COLOUR || pixel(vram, 192, y) == FILL_COLOUR) return false;
    }
    for (int x = 127; x <= 192; x++) {
        if (pixel(vram, x, 63) == FILL_COLOUR || pixel(vram, x, 128) == FILL_COLOUR) return false;
    }
    return true;
}

/// Where the calibration lives: beside the oracle itself, in .build/.
static bool calibrationPath(char *path, size_t size, const char *argv0) {
    char executable[PATH_MAX], resolved[PATH_MAX];
#ifdef __APPLE__
    uint32_t length = sizeof executable;
    if (_NSGetExecutablePath(executable, &length) != 0) return false;
#else
    snprintf(executable, sizeof executable, "%s", argv0);
#endif
    if (!realpath(executable, resolved)) return false;
    snprintf(path, size, "%s/vram-calibration", dirname(resolved));
    return true;
}

static char calibrationImage[PATH_MAX];
static void removeCalibrationImage(void) {
    if (calibrationImage[0]) unlink(calibrationImage);
}

/// Removes the temporary system folder and what the core put in it. Registered with atexit once the
/// folder exists, so every return and exit — an error's included — leaves nothing behind.
static void removeSystemDirectory(void) {
    DIR *folder = opendir(systemDirectory);
    for (struct dirent *entry; folder && (entry = readdir(folder));) {
        if (entry->d_name[0] == '.') continue;
        char path[PATH_MAX];
        snprintf(path, sizeof path, "%s/%s", systemDirectory, entry->d_name);
        unlink(path);
    }
    if (folder) closedir(folder);
    rmdir(systemDirectory);
}

/// On a signal (Ctrl-C, a kill), with only async-signal-safe calls: the remembered links, then the
/// folder; then the signal's own end. A crash in the core is the one way out that can leave the folder.
static void removeOnSignal(int signal) {
    for (int i = 0; i < linkCount; i++) unlink(links[i]);
    rmdir(systemDirectory);
    struct sigaction standard = { .sa_handler = SIG_DFL };
    sigaction(signal, &standard, NULL);
    raise(signal);
}

static int usage(const char *why) {
    if (why) fprintf(stderr, "oracle: %s\n", why);
    fprintf(stderr, "usage: oracle <core.dylib> --bios <file> [--exe <file>] [--frames <n>] [--frame-trace <out>] [--log <out>] [--ram-dump <out>] [--vram-dump <out>]\n"
                    "       oracle <core.dylib> --calibrate <out> [--log <out>]\n");
    return 2;
}

/// The core's state, serialized after a frame into a buffer allocated once: of it, a run reads only
/// VRAM's 1 MB at the calibrated offset. The size check is a tripwire, not a proof: the state's size,
/// exactly 11 MiB, looks like a fixed capacity, so VRAM could move within it unseen. A moved offset
/// reads other bytes, which disagree with the other consoles' VRAM — on the calibration's own image too,
/// where they agree — and never agree falsely; and build.sh calibrates again on every build.
static size_t (*serializeSize)(void);
static bool (*serialize)(void *, size_t);
static uint8_t *state;
static size_t stateSize, vramOffset;
static bool snapshot(void) {
    size_t size = serializeSize();
    if (size != stateSize) {
        note("[oracle] the core's state is %zu bytes, not the calibrated %zu: VRAM may have moved. Run build.sh to calibrate again\n",
             size, stateSize);
        return false;
    }
    if (!serialize(state, stateSize)) {
        note("[oracle] the core's state couldn't be serialized\n");
        return false;
    }
    return true;
}

#define CORE_FUNCTION(name) __typeof__(&name) p_##name = (__typeof__(&name))dlsym(core, #name); \
    if (!p_##name) { fprintf(stderr, "the core has no %s\n", #name); return 1; }

int main(int argc, char **argv) {
    const char *corePath = argc > 1 ? argv[1] : NULL, *bios = NULL, *exe = NULL, *frameTrace = NULL, *logPath = NULL,
               *ramDump = NULL, *vramDump = NULL, *calibrate = NULL;
    long frames = 60;
    bool framesGiven = false;
    // A misspelled flag or a bad number is an error, never a default: a short run would read as agreement.
    for (int i = 2; i < argc; i += 2) {
        if (i + 1 >= argc) return usage("a flag without its value");
        const char *value = argv[i + 1];
        if (!strcmp(argv[i], "--bios")) bios = value;
        else if (!strcmp(argv[i], "--exe")) exe = value;
        else if (!strcmp(argv[i], "--frame-trace")) frameTrace = value;
        else if (!strcmp(argv[i], "--log")) logPath = value;
        else if (!strcmp(argv[i], "--ram-dump")) ramDump = value;
        else if (!strcmp(argv[i], "--vram-dump")) vramDump = value;
        else if (!strcmp(argv[i], "--calibrate")) calibrate = value;
        else if (!strcmp(argv[i], "--frames")) {
            char *end;
            frames = strtol(value, &end, 10);
            if (!*value || *end || frames < 0) return usage("--frames needs a whole number of at least 0");
            framesGiven = true;
        } else return usage("an unknown flag");
    }
    if (!corePath) return usage(NULL);
    if (calibrate && (bios || exe || frameTrace || ramDump || vramDump || framesGiven)) {
        return usage("--calibrate runs its own image for one frame: it takes only --log");
    }
    if (!calibrate && !bios) return usage(NULL);
    // The core by its physical path: the calibration names the one it was made with.
    char physicalCore[PATH_MAX];
    if (!realpath(corePath, physicalCore)) { perror(corePath); return 1; }

    // VRAM's place in the core's state, found by build.sh's calibration. A run without one, or with
    // another core than the one calibrated, refuses to start: its frame records' VRAM checksums would
    // mean nothing.
    if (!calibrate) {
        char calibration[PATH_MAX], calibratedCore[1024];
        if (!calibrationPath(calibration, sizeof calibration, argv[0])) { perror("the oracle's own path"); return 1; }
        FILE *file = fopen(calibration, "r");
        bool parsed = file && fscanf(file, "offset %zu size %zu core %1023[^\n]", &vramOffset, &stateSize, calibratedCore) == 3;
        if (file) fclose(file);
        if (!parsed || stateSize < VRAM_BYTES || vramOffset > stateSize - VRAM_BYTES) {
            fprintf(stderr, "oracle: no VRAM calibration at %s (or one from before it named its core): run build.sh, which calibrates after building\n", calibration);
            return 1;
        }
        if (strcmp(calibratedCore, physicalCore) != 0) {
            fprintf(stderr, "oracle: the VRAM calibration at %s is for the core %s, not %s: VRAM may sit elsewhere in this one's state. Use that core, or calibrate this one with build.sh\n",
                    calibration, calibratedCore, physicalCore);
            return 1;
        }
    }
    if (logPath && !(logFile = fopen(logPath, "w"))) { perror(logPath); return 1; }

    // A system folder holding only a link to the user's BIOS.
    char template[] = "/tmp/istation-oracle-XXXXXX";
    if (!mkdtemp(template)) { perror("mkdtemp"); return 1; }
    snprintf(systemDirectory, sizeof systemDirectory, "%s", template);
    atexit(removeSystemDirectory);
    struct sigaction cleanup = { .sa_handler = removeOnSignal };
    sigaction(SIGINT, &cleanup, NULL);
    sigaction(SIGTERM, &cleanup, NULL);
    sigaction(SIGHUP, &cleanup, NULL);

    // The calibration's image, built here into a temporary file of its own, removed on every exit.
    if (calibrate) {
        static uint8_t image[BIOS_BYTES];
        buildCalibrationImage(image);
        snprintf(calibrationImage, sizeof calibrationImage, "/tmp/istation-calibration-XXXXXX");
        int descriptor = mkstemp(calibrationImage);
        if (descriptor < 0) { calibrationImage[0] = 0; perror("mkstemp"); return 1; }
        atexit(removeCalibrationImage);
        remember(calibrationImage);
        if (write(descriptor, image, sizeof image) != (ssize_t)sizeof image || close(descriptor) != 0) {
            perror(calibrationImage);
            return 1;
        }
        note("[calibration] image: %zu bytes of code built here, FNV-1a 64 0x%016llX\n", sizeof image,
             (unsigned long long)fnv1a64(image, sizeof image));
        bios = calibrationImage;
    }

    // A PS1 BIOS is 512 KB; SwanStation runs on without one it rejects, which would trace nothing useful.
    struct stat biosInfo;
    if (stat(bios, &biosInfo) != 0) { perror(bios); return 1; }
    if (!S_ISREG(biosInfo.st_mode) || biosInfo.st_size != BIOS_BYTES) {
        fprintf(stderr, "%s: %lld bytes, not a 512 KB BIOS image\n", bios, (long long)biosInfo.st_size);
        return 1;
    }
    char biosName[PATH_MAX], link[PATH_MAX];
    if (!realpath(bios, biosPath)) { perror(bios); return 1; }
    snprintf(biosName, sizeof biosName, "%s", biosPath);
    snprintf(link, sizeof link, "%s/%s", systemDirectory, basename(biosName));
    if (symlink(biosPath, link) != 0) { perror("symlink"); return 1; }
    remember(link);

    void *core = dlopen(corePath, RTLD_NOW | RTLD_LOCAL);
    if (!core) { fprintf(stderr, "%s\n", dlerror()); return 1; }
    CORE_FUNCTION(retro_set_environment)
    CORE_FUNCTION(retro_set_video_refresh)
    CORE_FUNCTION(retro_set_audio_sample)
    CORE_FUNCTION(retro_set_audio_sample_batch)
    CORE_FUNCTION(retro_set_input_poll)
    CORE_FUNCTION(retro_set_input_state)
    CORE_FUNCTION(retro_init)
    CORE_FUNCTION(retro_deinit)
    CORE_FUNCTION(retro_load_game)
    CORE_FUNCTION(retro_unload_game)
    CORE_FUNCTION(retro_run)
    CORE_FUNCTION(retro_get_memory_data)
    CORE_FUNCTION(retro_get_memory_size)
    CORE_FUNCTION(retro_serialize_size)
    CORE_FUNCTION(retro_serialize)
    serializeSize = p_retro_serialize_size;
    serialize = p_retro_serialize;

    p_retro_set_environment(environment);
    p_retro_set_video_refresh(videoRefresh);
    p_retro_set_audio_sample(audioSample);
    p_retro_set_audio_sample_batch(audioSampleBatch);
    p_retro_set_input_poll(inputPoll);
    p_retro_set_input_state(inputState);
    p_retro_init();

    struct retro_game_info game = { .path = exe };
    if (!p_retro_load_game(exe ? &game : NULL)) {
        fprintf(stderr, "the core refused to start (%s)\n", exe ? exe : supportsNoGame ? "no content" : "no content, which it doesn't support");
        return 1;
    }
    // Both VRAM answers given: a core that no longer declares one may draw VRAM some other way.
    for (size_t i = 0; i < FIXED_ANSWERS; i++) {
        if (!fixedAnswered[i]) {
            note("[option] the core never declared %s: VRAM can't be recorded as the hardware's\n", fixedAnswers[i].key);
            return 1;
        }
    }
    // Nothing in either port, as on the Swift console: libretro assumes a joypad in every port.
    void (*setPortDevice)(unsigned, unsigned) = (void (*)(unsigned, unsigned))dlsym(core, "retro_set_controller_port_device");
    if (!setPortDevice) { fprintf(stderr, "the core has no retro_set_controller_port_device\n"); return 1; }
    for (unsigned port = 0; port < 2; port++) setPortDevice(port, RETRO_DEVICE_NONE);
    note("[ports] 1 and 2: nothing plugged in\n");

    if (calibrate) {
        // One frame, then the whole state searched for the pattern: the one time a byte outside VRAM's
        // 1 MB is looked at, and only to find where that 1 MB starts.
        p_retro_run();
        stateSize = p_retro_serialize_size();
        state = stateSize ? malloc(stateSize) : NULL;
        if (!state || !p_retro_serialize(state, stateSize)) {
            note("[calibration] the core's state (%zu bytes) couldn't be serialized\n", stateSize);
            return 1;
        }
        size_t found = 0;
        const size_t upload = ((size_t)256 * VRAM_WIDTH + 512) * 2;
        for (size_t at = 0; stateSize >= VRAM_BYTES && at <= stateSize - VRAM_BYTES; at++) {
            if (state[at + upload] == (uint8_t)calibrationUpload[0][0] && holdsCalibration(state + at)) {
                found++;
                vramOffset = at;
            }
        }
        if (found != 1) {
            note("[calibration] the pattern is in the core's %zu-byte state %zu times, not once: VRAM can't be found. "
                 "A changed pin or GPU option may have moved it\n", stateSize, found);
            return 1;
        }
        FILE *out = fopen(calibrate, "w");
        if (!out || fprintf(out, "offset %zu\nsize %zu\ncore %s\n", vramOffset, stateSize, physicalCore) < 0 || fclose(out) != 0) {
            perror(calibrate);
            return 1;
        }
        note("[calibration] VRAM at offset %zu of the core's %zu-byte state, FNV-1a 64 0x%016llX; written to %s, for the core %s\n",
             vramOffset, stateSize, (unsigned long long)fnv1a64(state + vramOffset, VRAM_BYTES), calibrate, physicalCore);
        free(state);
        p_retro_unload_game();
        p_retro_deinit();
        if (logFile && fclose(logFile) != 0) { perror(logPath); return 1; }
        return 0;
    }

    // VRAM, for the frame records and --vram-dump: the state serialized after every frame.
    bool recordVram = frameTrace || vramDump;
    if (recordVram && !(state = malloc(stateSize))) { perror("the state's buffer"); return 1; }

    FILE *trace = frameTrace ? fopen(frameTrace, "wb") : NULL;
    if (frameTrace && !trace) { perror(frameTrace); return 1; }
    if (trace) {
        fwrite("ISTR", 1, 4, trace);
        put(trace, 1, 2); // version
        put(trace, 2, 1); // per frame
        put(trace, 0, 1);
        put(trace, 0, 4);
        put(trace, 0, 4);
    }
    for (long frame = 0; frame < frames; frame++) {
        p_retro_run();
        if (recordVram && !snapshot()) return 1;
        if (!trace) continue;
        const uint8_t *ram = p_retro_get_memory_data(RETRO_MEMORY_SYSTEM_RAM);
        size_t size = p_retro_get_memory_size(RETRO_MEMORY_SYSTEM_RAM);
        if (!ram || size != 0x200000) { // the format's checksum is over exactly 2 MB of guest RAM
            fprintf(stderr, "the core's system RAM is %zu bytes at %p, not 2 MB\n", size, (const void *)ram);
            return 1;
        }
        fputc(0x03, trace);
        put(trace, (uint64_t)frame, 8);
        put(trace, fnv1a64(ram, size), 8);
        put(trace, fnv1a64(state + vramOffset, VRAM_BYTES), 8);
        put(trace, 0, 8); // no sound until v0.2.0
    }
    if (trace && (ferror(trace) || fclose(trace) != 0)) { perror(frameTrace); return 1; }
    note("[oracle] %ld frames, RAM %zu bytes; VRAM at offset %zu of the %zu-byte state\n", frames,
         p_retro_get_memory_size(RETRO_MEMORY_SYSTEM_RAM), vramOffset, stateSize);
    if (ramDump) {
        const uint8_t *ram = p_retro_get_memory_data(RETRO_MEMORY_SYSTEM_RAM);
        size_t size = p_retro_get_memory_size(RETRO_MEMORY_SYSTEM_RAM);
        FILE *dump = fopen(ramDump, "wb");
        if (!dump || !ram || fwrite(ram, 1, size, dump) != size || fclose(dump) != 0) { perror(ramDump); return 1; }
    }
    if (vramDump) {
        if (frames == 0 && !snapshot()) return 1; // no frame ran: VRAM as the core starts
        FILE *dump = fopen(vramDump, "wb");
        if (!dump || fwrite(state + vramOffset, 1, VRAM_BYTES, dump) != VRAM_BYTES || fclose(dump) != 0) {
            perror(vramDump);
            return 1;
        }
    }
    free(state);

    p_retro_unload_game();
    p_retro_deinit();
    if (logFile && fclose(logFile) != 0) { perror(logPath); return 1; }
    return 0;
}
