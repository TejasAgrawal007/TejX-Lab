Hold circuits through a router's short control-channel loss instead of tearing them down, and reconcile them from the router's own report once it's back.

Config
- Routers advertise a new control-plane-only capability, -4.
- `network` options get `circuitHoldGrace`, a Go duration string (default one minute) loaded into `CircuitHoldGrace`; 0 turns holding off, and a value `time.ParseDuration` rejects or that comes out below zero fails the load.

A capable router drops (grace not 0)
- Circuits whose path starts or ends there are held; one that only passes through is rerouted around it as today, and held only if that reroute fails.
- That reroute first waits for any reroute of the circuit already in flight, then runs only if the circuit still uses the router.
- Routers without the capability, and every router at grace 0, keep today's handling: only circuits using one of the router's links get rerouted or removed.

While it's held
- It stays on its path, never rerouted, and no path router gets an unroute for it.
- A reroute still in flight is abandoned like a rejected one; routers it hasn't reached get no route. Unless it followed a router loss, the circuit keeps its path.
- One `held` event the first time, none when another router's loss holds it too. Subscriptions accept `held` and `resumed` in their `include` list.
- Another path router disconnects -> held for it too if capable, removed if not.
- Not resumed within the grace after the latest disconnect that held it -> removed; a report racing that expiry resolves it exactly once (resumed or removed). Deleting a router it's held for removes it immediately.
- Removed at most once, like any circuit: connected path routers get an unroute, one `deleted` event.

Router side
- Once `Forwarder.StartScanner(ctrls)` has run (same signature), the forwarder reports its circuits to a controller each time that controller is added or reconnects: content type 1070 on its channel, a serialized `ctrl_pb.CircuitConfirmation` whose `CircuitIds` are exactly the circuits it has a route for from that controller; an empty report still goes out.

Controller side, per report
- Not on the router's current connection -> ignored.
- Held for the reporter but missing from the report -> removed right away.
- A report counts only for holds waiting on the reporter when it arrives; a hold that starts later needs a new report.
- A listed circuit held for the reporter counts as reported by it; it resumes once every router it's held for has reported it, and a router that drops again has to report again. Resuming keeps the path, emits `resumed`, ends the hold.
- Listed, known, current path without the reporter -> unrouted on the reporter. Still routed through it, or never known -> left alone.
- The idle scanner's confirmation (content type 1034) keeps its handling, unrouting unknown circuits included.

Reroutes (link loss, router loss, periodic improvement)
- The circuit gets its new path only once that path is in place.
- A new-path router rejects -> the circuit keeps its old path and every router that accepted is returned: still connected since the reroute began, it gets its old-path route back if it's on the old path, an unroute if it's only on the new one or the circuit was removed meanwhile; routers that rejected, or were never asked, get nothing.
- A failed periodic improvement leaves the circuit where it was; a failed router-loss reroute holds or removes it as above.
