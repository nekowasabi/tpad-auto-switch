------------------------------ MODULE TpadAutoSwitch ------------------------------
EXTENDS FiniteSets, Naturals

CONSTANT Macs
ASSUME IsFiniteSet(Macs) /\ Cardinality(Macs) >= 2
VARIABLE s

Active(x) == ~x.locked /\ ~x.sleeping
Owners == {m \in Macs : s[m].connected}

Init == s = [m \in Macs |-> [locked |-> TRUE, sleeping |-> FALSE,
                            connected |-> FALSE, yielded |-> FALSE, pending |-> "none"]]

Intent(x) ==
    IF Active(x) /\ ~x.yielded THEN IF x.connected THEN "none" ELSE "connect"
    ELSE IF x.connected THEN "release" ELSE "none"

Schedule(x) ==
    IF x.pending = "none" THEN [x EXCEPT !.pending = Intent(x)] ELSE x

Put(m, x) == s' = [s EXCEPT ![m] = x]

Lock(m)      == Put(m, Schedule([s[m] EXCEPT !.locked = TRUE]))
Unlock(m)    == Put(m, Schedule([s[m] EXCEPT !.locked = FALSE, !.yielded = FALSE]))
WillSleep(m) == Put(m, Schedule([s[m] EXCEPT !.sleeping = TRUE]))
DidWake(m)   == Put(m, Schedule([s[m] EXCEPT !.sleeping = FALSE, !.yielded = FALSE]))
RetryTick(m) == Put(m, Schedule(s[m]))
\* The user runs `switch` on m: hand the trackpad over if m holds it, otherwise try to take it now.
Toggle(m)    == Put(m, Schedule([s[m] EXCEPT !.yielded = s[m].connected]))
\* Another Mac on the LAN runs `switch`: m hands the trackpad over if it holds it.
HandOver(m)  == s[m].connected /\ Put(m, Schedule([s[m] EXCEPT !.yielded = TRUE]))

ConnectSuccess(m) ==
    /\ s[m].pending = "connect"
    /\ Owners = {}
    /\ Put(m, Schedule([s[m] EXCEPT !.connected = TRUE, !.pending = "none"]))

ConnectTimeout(m) ==
    /\ s[m].pending = "connect"
    /\ Put(m, [s[m] EXCEPT !.pending = "none"])

Disconnect(m) ==
    /\ s[m].pending = "release"
    /\ Put(m, Schedule([s[m] EXCEPT !.connected = FALSE, !.pending = "none"]))

LinkLoss(m) ==
    /\ s[m].connected /\ s[m].pending = "none"
    /\ Put(m, [s[m] EXCEPT !.connected = FALSE])

Next == \E m \in Macs :
    \/ Lock(m) \/ Unlock(m) \/ WillSleep(m) \/ DidWake(m) \/ RetryTick(m) \/ Toggle(m) \/ HandOver(m)
    \/ ConnectSuccess(m) \/ ConnectTimeout(m) \/ Disconnect(m) \/ LinkLoss(m)

Fairness == \A m \in Macs :
    /\ WF_s(RetryTick(m))
    /\ WF_s(ConnectSuccess(m) \/ ConnectTimeout(m))
    /\ WF_s(Disconnect(m))
    /\ SF_s(ConnectSuccess(m))

Spec == Init /\ [][Next]_s /\ Fairness

TypeOK == s \in [Macs -> [locked: BOOLEAN, sleeping: BOOLEAN, connected: BOOLEAN, yielded: BOOLEAN,
                          pending: {"none", "connect", "release"}]]
Exclusive == Cardinality(Owners) <= 1
InactiveSafe == \A m \in Macs :
    (~Active(s[m]) /\ s[m].connected) => s[m].pending = "release"
SingleFlight == \A m \in Macs :
    /\ (s[m].pending = "connect" => ~s[m].connected)
    /\ (s[m].pending = "release" => s[m].connected)

OnlyActiveStarts == [][\A m \in Macs :
    (s[m].pending # "connect" /\ s'[m].pending = "connect") => Active(s'[m])]_s

NoSteal == [][\A m \in Macs :
    (Active(s[m]) /\ s[m].connected /\ s[m].pending = "none")
        => (s'[m].connected \/ LinkLoss(m))]_s

EventuallyRelease == \A m \in Macs :
    (~Active(s[m]) /\ s[m].connected) ~> ~s[m].connected

YieldReleases == \A m \in Macs : (s[m].yielded /\ s[m].connected) => s[m].pending = "release"

YieldNoRetake == [][\A m \in Macs :
    (s[m].yielded /\ s'[m].yielded /\ ~s[m].connected) => ~s'[m].connected]_s

Solo(m) == {n \in Macs : Active(s[n]) /\ ~s[n].yielded} = {m}
SoloProgress == \A m \in Macs : (<>[]Solo(m)) => ([]<>s[m].connected)
========================================================================
