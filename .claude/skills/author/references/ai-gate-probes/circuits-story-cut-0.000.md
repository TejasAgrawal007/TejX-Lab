Hold circuits through a router's short control-channel loss instead of tearing them down; reconcile them from its report once back. Routers advertise control-plane-only capability -4; `network` option `circuitHoldGrace` (default one minute) -> `CircuitHoldGrace`; 0 = off; unparsable or negative -> load fails.

A capable router drops
- Circuits whose path starts or ends there are held; a transit one is rerouted as today, held only if that fails.
- That reroute waits for any in flight, then runs only if the circuit still uses it.
- Routers without the capability, or at grace 0: today's handling.

While it's held
- Stays on its path, never rerouted; no path router gets an unroute.
- A reroute in flight is abandoned like a rejected one; unless it followed a router loss, the circuit keeps its path.
- One `held` event the first time, none when another router's loss holds it too; subscriptions accept `held`/`resumed` in `include`.
- Another path router drops -> held for it too if capable, else removed.
- Not resumed within the grace of the latest disconnect that held it -> removed; a racing report resolves it exactly once; deleting a router it's held for removes it at once.
- Removed at most once: connected path routers get an unroute, one `deleted` event.

Router side
- after `Forwarder.StartScanner(ctrls)` (same signature): each controller add or reconnect gets content type 1070, a `ctrl_pb.CircuitConfirmation` whose `CircuitIds` are exactly the circuits routed from it; empty reports still go out

Per report
- from a superseded connection -> ignored
- held for the reporter but not listed -> removed right away
- counts only for holds already waiting; a later hold needs a new report
- listed + held for the reporter -> reported; resumes once every router it's held for has reported since its latest drop: path kept, `resumed`, hold ends
- listed, known, not on its path -> unrouted there; still routed through it or never known -> left alone
- idle scanner confirmation (1034): unchanged, unknown circuits still unrouted

Reroutes
- new path applied only once in place
- a new-path router rejects -> old path kept; accepting routers still connected get the old-path route back, or an unroute if not on it or the circuit is gone; others get nothing
- failed periodic improvement -> circuit stays; failed router-loss reroute -> held or removed (above)
