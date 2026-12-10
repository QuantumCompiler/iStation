// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Testing

/// The suites whose fakes hold a synchronous call — the search, a resolve, a whole read — by blocking
/// the thread it runs on. The view-models make those calls on detached tasks, which run on Swift's
/// shared pool, as wide as the Mac has cores: on a runner of three, a few such tests running side by
/// side held every thread, and nothing could reach the point where a test lets its calls go (v0.1.0's
/// first CI runs, 2026-12-10). Serialized, at most one test holds the pool's threads at a time; the
/// target's other suites, and every other target, still run in parallel.
@Suite(.serialized) struct HeldCallSuites {}
