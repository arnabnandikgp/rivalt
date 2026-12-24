"""Host-only dynamic membership, read dependencies and service under writes."""

from dataclasses import dataclass, replace
from collections import deque
from math import ceil
import json
from reference import SIZES


@dataclass(frozen=True)
class Scope:
    generation: int
    owner: int
    cash: int
    seq: int = 0
    rights: int = 0
    live: bool = True


class Register:
    def __init__(self):
        self.rows = {}
        self.current = {}
        self.peer = 0
        self.book = 0
        self.touched = set()

    def write(self, k, s):
        self.rows[k] = s
        self.touched.add(k)
        self.book += 1

    def evidence(self, k):
        return (self.rows[k], self.peer if k % 3 == 0 else None)

    def review(self, k, observation):
        if k not in self.touched or self.evidence(k) != observation:
            return False
        self.current[k] = observation
        self.touched.remove(k)
        return True

    def move_peer(self):
        self.peer += 1
        self.book += 1
        self.touched.update(k for k in self.rows if k % 3 == 0)

    def sealable(self, version):
        if (
            version != self.book
            or self.touched
            or self.current.keys() != self.rows.keys()
        ):
            return False
        return all(self.current[k] == self.evidence(k) for k in self.rows)


def lifecycle():
    r = Register()
    for k in range(80):
        r.write(k, Scope(1, k // 2, 40))
    old = [r.evidence(k) for k in range(80)]

    def drain():
        for k in sorted(r.touched, reverse=True):
            assert r.review(k, r.evidence(k))
            assert not r.review(k, r.evidence(k))
        assert r.sealable(r.book)

    drain()
    stale = r.book
    for k in range(40):
        r.write(k, replace(r.rows[k], live=False, seq=1, cash=0, rights=2))
    assert not r.sealable(stale)
    drain()
    # Retain tombstones until rights are settled. Each old identity remains distinct.
    paid = {}
    for k in range(40):
        s = r.rows[k]
        assert not s.live and s.rights == 2
        paid[k, s.generation] = s.rights
        r.write(k, replace(s, rights=0, seq=2))
        assert not r.review(k, old[k])
    drain()
    for k in range(40):
        prev = r.rows[k]
        assert not (prev.rights or prev.live or prev.cash)
        r.write(k, Scope(prev.generation + 1, prev.owner, 40))
        assert not r.review(k, old[k])
    drain()
    assert sum(paid.values()) == 80 and len(r.rows) == 80
    ticket = r.book
    r.write(80, Scope(1, 901, 50))
    assert not r.sealable(r.book)
    drain()
    assert not r.sealable(ticket)
    r.move_peer()
    affected = len(r.touched)
    assert affected == 27 and not r.sealable(r.book)
    assert not r.review(60, old[60])
    drain()
    # A cash change and its inverse must each be observable even if the final bytes agree economically.
    for k in r.rows:
        before = r.evidence(k)
        s = r.rows[k]
        r.write(k, replace(s, cash=s.cash + 1, seq=s.seq + 1))
        r.write(k, replace(s, seq=s.seq + 2))
        assert not r.review(k, before)
    assert not r.sealable(r.book)
    drain()
    return dict(
        retired=40,
        reentered=40,
        live=len(r.rows),
        separate_rights=sum(paid.values()),
        peer_fanout=affected,
        writer_counter=r.book,
        identical_value_rewrites=len(r.rows),
    )


def serve(p, policy, pattern):
    # One work unit reads one 40-row page. The alternative presumes all risk and
    # exposure conditions can be proved from rollups. A final commit is atomic with
    # the last unit. That assumption is optimistic for the signed eager path.
    todo = deque(range(p))
    dirty = set(todo)
    plans = discarded = reads = updates = 0
    for turn in range(1, 1001):
        if turn <= 500:
            count = {
                "quiet": 0,
                "hot": 1,
                "spread": 9,
                "ahead": 10,
                "equal": 10,
                "missed": 9,
                "reprice": 0,
            }[pattern]
            edits = (
                [0]
                if pattern == "hot"
                else [
                    ((turn - (1 if pattern == "ahead" else 2)) * count + i) % p
                    for i in range(count)
                ]
            )
            global_change = pattern == "reprice" and turn % 7 == 0
            if global_change:
                edits = list(range(p))
            updates += len(edits)
            if edits:
                if policy == "restart" or global_change:
                    todo = deque(range(p))
                    dirty = set(todo)
                elif policy != "writer":
                    for k in edits:
                        if k not in dirty:
                            todo.append(k)
                            dirty.add(k)
                else:
                    # Synchronous writers service each changed page in addition to the keeper.
                    for k in edits:
                        if k in dirty:
                            todo.remove(k)
                            dirty.remove(k)
                discarded += plans
                plans = 0
            if pattern == "missed" and turn % 8 == 0:
                continue
        for _ in range(10):
            if todo:
                k = todo.popleft()
                dirty.remove(k)
                reads += 1
            elif policy in ("eager", "restart"):
                plans += 1
            if not dirty and (policy in ("ratio", "writer") or plans == p):
                assert not todo
                return dict(
                    turn=turn,
                    active=turn <= 500,
                    reads=reads,
                    plans=plans,
                    discarded=discarded,
                    writer_work=updates
                    if policy == "writer" and pattern != "reprice"
                    else 0,
                )
    raise AssertionError("quiet tail did not drain")


def run():
    results = {}
    for n in SIZES:
        p = ceil(n / 40)
        results[n] = {
            pattern: {
                policy: serve(p, policy, pattern)
                for policy in ("restart", "eager", "ratio", "writer")
            }
            for pattern in (
                "quiet",
                "hot",
                "spread",
                "ahead",
                "equal",
                "missed",
                "reprice",
            )
        }
    wide = results[10000]
    assert not wide["hot"]["eager"]["active"] and wide["hot"]["ratio"]["active"]
    assert (
        not wide["reprice"]["ratio"]["active"] and not wide["equal"]["ratio"]["active"]
    )
    assert wide["equal"]["writer"]["active"]
    return dict(lifecycle=lifecycle(), service=results)


if __name__ == "__main__":
    print(json.dumps(run(), indent=2))
