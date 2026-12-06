"""Two-market fee/custody differential. Standard library, deterministic, no runtime dependencies."""
from collections import Counter
from copy import deepcopy
from dataclasses import dataclass, field
import json
from pathlib import Path
import random

MARKETS = 2
OWNERS = 8
SHARDS = 4

@dataclass
class Reference:
    cash: list = field(default_factory=lambda: [0]*OWNERS)
    reserved: list = field(default_factory=lambda: [0]*OWNERS)
    pool: list = field(default_factory=lambda: [0]*MARKETS)
    insurance: list = field(default_factory=lambda: [0]*MARKETS)
    earned: list = field(default_factory=lambda: [0]*MARKETS)
    swept: list = field(default_factory=lambda: [0]*MARKETS)
    vault: int = 0

    def available(self, market):
        return self.earned[market]//4-self.swept[market]

    def apply(self, op, user, m, n):
        free = self.cash[user]-self.reserved[user]
        if n < 1:
            return False
        if op == 'deposit':
            self.cash[user]+=n
            self.vault+=n
        elif op in ('withdraw','fill','collect','reserve'):
            if free<n:
                return False
            if op=='reserve':
                self.reserved[user]+=n
            else:
                self.cash[user]-=n
                if op=='withdraw':
                    self.vault-=n
                elif op=='fill':
                    self.earned[m]+=n
                else:
                    self.pool[m]+=n
        elif op=='release':
            if n>self.reserved[user]:
                return False
            self.reserved[user]-=n
        elif op=='pay':
            if n>self.pool[m]:
                return False
            self.pool[m]-=n
            self.cash[user]+=n
        elif op=='sweep':
            due=self.available(m)
            if due==0:
                return False
            self.swept[m]+=due
            self.vault-=due
            self.insurance[m]+=due
        elif op=='insurance':
            if n>self.insurance[m]:
                return False
            self.insurance[m]-=n
            self.pool[m]+=n
            self.vault+=n
        else:
            raise ValueError(op)
        return True

@dataclass
class Local:
    envelope: int = 0
    posted: int = 0
    pool: list = field(default_factory=lambda: [0]*MARKETS)
    vault: int = 0
    owners: list = field(default_factory=lambda: [[0,0] for _ in range(OWNERS)])
    counters: list = field(default_factory=lambda: [[0]*SHARDS for _ in range(MARKETS)])
    protocol: list = field(default_factory=lambda: [0]*MARKETS)
    carry: list = field(default_factory=lambda: [0]*MARKETS)
    funds: list = field(default_factory=lambda: [0]*MARKETS)

    def apply(self, op, user, m, amount):
        cash,reserve=self.owners[user]
        if amount<=0:
            return False
        if op=='fill':
            if cash-amount<reserve:
                return False
            self.owners[user][0]-=amount
            self.counters[m][user%SHARDS]+=amount
        elif op=='sweep':
            raw=sum(self.counters[m])
            due, residue=divmod(self.carry[m]+raw,4)
            if due==0:
                return False
            self.envelope-=raw
            self.posted+=raw-due
            self.protocol[m]+=raw-due
            self.carry[m]=residue
            self.counters[m]=[0]*SHARDS
            self.funds[m]+=due
            self.vault-=due
        elif op in ('reserve','release'):
            locked=reserve+(amount if op=='reserve' else -amount)
            if not 0<=locked<=cash:
                return False
            self.owners[user][1]=locked
        elif op=='insurance':
            if self.funds[m]<amount:
                return False
            self.funds[m]-=amount
            self.pool[m]+=amount
            self.vault+=amount
        else:
            delta=amount if op in ('deposit','pay') else -amount
            if cash+delta<reserve or (op=='pay' and self.pool[m]<amount):
                return False
            self.owners[user][0]+=delta
            self.envelope+=delta
            if op in ('withdraw','deposit'):
                self.vault+=delta
            elif op in ('collect','pay'):
                self.pool[m]-=delta
            else:
                raise ValueError(op)
        return True

def compare(ref,local):
    assert ref.cash==[v[0] for v in local.owners]
    assert ref.reserved==[v[1] for v in local.owners]
    assert ref.vault==local.vault and ref.pool==local.pool and ref.insurance==local.funds
    raw=sum(map(sum,local.counters))
    assert local.envelope==sum(ref.cash)+raw
    assert local.vault==local.envelope+local.posted+sum(local.pool)
    for m, rows in enumerate(local.counters):
        due,carry=divmod(local.carry[m]+sum(rows),4)
        assert (due,carry)==(ref.available(m),ref.earned[m]%4)
        assert local.protocol[m]+sum(rows)-due==ref.earned[m]-ref.earned[m]//4
    assert local.posted+raw==sum(ref.earned)-sum(ref.swept)

def main():
    from itertools import product
    directed=0
    for locations in product(range(SHARDS),repeat=4):
        ref,local=Reference(),Local()
        for i in locations:
            for op in ('deposit','fill'):
                assert ref.apply(op,i,0,1) and local.apply(op,i,0,1)
                compare(ref,local)
            directed+=1
        assert ref.available(0)==1 and sum(ref.cash)==0
        assert ref.apply('sweep',0,0,1) and local.apply('sweep',0,0,1)
        compare(ref,local)
    counts=Counter()
    ops='deposit withdraw fill collect reserve release pay sweep insurance'.split()
    for seed in range(16):
        rng=random.Random(seed)
        r,l=Reference(),Local()
        for _ in range(1200):
            old_ref,old_local=deepcopy(r),deepcopy(l)
            for _ in range(rng.choice((1,1,2,3))):
                op=rng.choice(ops)
                args=(op,rng.randrange(OWNERS),rng.randrange(MARKETS),rng.randrange(1,13))
                ok=r.apply(*args)
                assert ok==l.apply(*args)
                counts[op+(' passed' if ok else ' refused')]+=1
                if not ok:
                    r,l=old_ref,old_local
                    counts['bundles rolled back']+=1
                    break
                compare(r,l)
            compare(r,l)
    assert all(counts[op+' passed'] for op in ops)
    print(json.dumps({'distributed_fee_prefixes':directed,'seeds':16,'bundles':19200,'attempts':counts},indent=2))

if __name__=='__main__':
    main()
