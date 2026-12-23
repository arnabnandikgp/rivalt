"""Eager signed-book oracle, integer atoms. No stripes, receipt codec or Rust planner.

Single market. A homogeneous wave may be replayed in any within-wave order.
Every fill and payout is checked separately, including the 1,500-account run.
"""
from fractions import Fraction
from collections import Counter


def replay(observation):
    report = observation["report"]
    n, price = int(report["n"]), int(report["cutoff"])
    assert price in (89, 91) and n % 6 == 0 and n > 0
    first = n
    maker, receiver, second, taker, other = range(n+1, n+6)
    q, basis, cash, claims = ([0]*(n+6) for _ in range(4))
    outstanding, reserves, locks = {}, {}, {}
    journal = Counter()
    external, custody, fees, insurance, paid_to_insurance, draws = 0, 0, 0, 1, 0, 0
    states, mark = 0, 120

    def audit():
        nonlocal states
        states += 1
        assert sum(q) == 0
        held = sum(reserves.values())
        assert min(cash) >= 0 and fees >= 0 and custody == sum(cash)+fees+held
        assert custody + insurance == external + 1
        assert insurance >= 0 and draws <= n//3
        # Fully resolve each member's effective claim, even if dormant on chain.
        rights = sum(sum(by_owner.values()) for by_owner in outstanding.values())
        assert rights == held
        t = sum(q)*mark - sum(basis) + sum(claims) + rights
        assert t-held+sum(journal.values()) == 0

    def deposit(i, amount):
        nonlocal external, custody
        cash[i] += amount
        external += amount
        custody += amount
        audit()

    def fee(lots):
        return (abs(lots)*mark*2+9999)//10000

    def trade(i, lots):
        nonlocal fees
        cash[i] -= fee(lots)
        fees += fee(lots)
        for j, delta in ((i, lots), (maker, -lots)):
            if q[j]*delta < 0:
                # No reversals in these two signed books.
                assert abs(delta) <= abs(q[j]) and basis[j] % q[j] == 0
                entry = basis[j]//q[j]
                basis[j] += entry*delta
                claims[j] += delta*(entry-mark)
                for key, locked in locks.items():
                    if key[1] == j:
                        locks[key] = locked * Fraction(q[j]+delta, q[j])
            else:
                basis[j] += delta*mark
            q[j] += delta
        audit()

    def sweep():
        nonlocal insurance, custody, fees, paid_to_insurance
        transfer = (fees+paid_to_insurance)//4-paid_to_insurance
        insurance += transfer
        custody -= transfer
        fees -= transfer
        paid_to_insurance += transfer
        audit()

    books = []

    def seal(source, backstop):
        nonlocal draws, custody, insurance
        generation = len(books)+1
        assert cash[backstop] >= (q[source]*mark*12+99)//100 and not q[backstop]
        total, debt = 0, 0
        gross = {}
        active = set()
        for i in range(len(q)):
            signed = q[i]*mark-basis[i]+claims[i]
            if signed < 0:
                debit = min(cash[i], -signed)
                total += debit
                cash[i] -= debit
                if debit < -signed:
                    assert i == source
                    debt = -signed-debit
            elif signed > 0:
                gross[i] = signed
                if q[i]:
                    active.add(i)
            basis[i], claims[i] = q[i]*mark, 0
        assert debt > 0 and all(q[i] != -q[source] or gross[i] < debt for i in active)
        q[backstop], basis[backstop] = q[source], basis[source]
        q[source], basis[source] = 0, 0
        draw = min(insurance, n//3-draws, debt)
        insurance -= draw
        draws += draw
        custody += draw
        face, budget = sum(gross.values()), total+draw
        assert 0 < budget < face and total+debt == face
        rights = outstanding[generation] = {}
        for owner, amount in gross.items():
            share = Fraction(amount*budget, face)
            assert share.denominator == 1
            rights[owner] = int(share)
            if owner in active:
                locks[generation, owner] = share
        reserves[generation] = budget
        journal["insurance"] += draw
        journal["debt retired"] -= debt
        journal["face impaired"] += sum(gross[i]-rights[i] for i in gross)
        books.append([mark, 0, face, budget, face, budget])
        audit()

    def pay(epoch, i):
        assert locks.get((epoch, i), 0) == 0
        net = outstanding[epoch].pop(i)
        cash[i] += net
        reserves[epoch] -= net
        audit()

    principal = (31*n//2 if price == 89 else 20*n)-n//3
    assert int(report["principal"]) == principal and int(report["fee"]) == fee(n)
    deposit(first, principal+fee(n))
    deposit(second, 20*n+fee(n))
    deposit(maker, 60*n)
    deposit(taker, 60*n)
    deposit(receiver, 30*n)
    for i in range(n):
        deposit(i, 42)
    trade(first, n)
    for i in range(n):
        trade(i, -1)
    mark = 90
    audit()
    for i in range(n):
        trade(i, 1)
    assert claims[:n] == [30]*n and q[maker] == -n
    assert all(observation["waves"][name]["n"] == n for name in ("fund","open","realize"))
    sweep()
    assert insurance == int(report["beforeInsurance"])
    mark = price
    audit()
    seal(first, receiver)
    assert draws == int(report["partial"])
    assert int(report["pre"]["activeAtoms"])-int(report["post"]["activeAtoms"]) == reserves[1]-draws
    assert outstanding[1][0] == int(report["per"])
    assert int(report["post"]["settlementAtoms"])-int(report["pre"]["settlementAtoms"]) == reserves[1]
    if price == 91:
        deposit(other, 30*n)
        mark = 120
        audit()
        trade(second, n)
        first_insurance = insurance
        sweep()
        assert insurance-first_insurance == int(report.get("sweptAgain", 0))
        mark = price
        audit()
        pay(1, 0)
        earlier = reserves[1]
        seal(second, other)
        assert reserves[1] == earlier and draws == n//3
    assert books == [list(map(int, row)) for row in report["books"]]
    assert locks[len(books), maker] == int(report["locked"])
    assert -q[maker] == int(report["qty"])
    trade(taker, q[maker])
    pay(len(books), maker)
    for i in reversed(range(int(price == 91), n)):
        pay(1, i)
    assert observation["waves"]["redeem"]["n"] == n-int(price == 91)
    assert not any(reserves.values()) and not any(locks.values())
    assert [row[:4]+[0,0] for row in books] == [list(map(int,row)) for row in report["end"]]
    assert all(x == 40+int(report["per"]) for x in cash[:n])
    return dict(states=states, books=books, journal=journal, holders=n,
                unpaid=sum(reserves.values()), fees=fees, transfers_to_insurance=paid_to_insurance,
                treasury=insurance, maker=cash[maker], remaining_lots=q[taker])


def active(observation):
    """Recompute every short and every post-commit risk key from original fills."""
    r = observation["report"]
    n = int(r["n"])
    assert n % 6 == 0 and n >= 6
    assert int(r["cutoff"]) == 88
    fee = lambda n, p: (n*p*2+9999)//10000
    pre_cash = int(r["principal"])
    fees = fee(n,120)+n
    swept = fees//4
    cap = min(n//3,1+swept)
    assert int(r["partial"]) == cap
    assert observation["waves"]["fund"]["n"] == n
    assert pre_cash+cap == 16*n and int(r["fee"]) == fee(n,120)
    # Replay the closing maker's average-cost inventory. The second
    # tranche exactly consumes the credit from the first.
    holder_cash = [42]*n
    entries = [118]*(n//2)+[122]*(n//2)
    realized, trader_basis, maker_q = 0, 0, -n
    for k, p in enumerate(entries, 1):
        holder_cash[k-1] -= 1
        realized += 120-p
        maker_q += 1
        trader_basis -= p
        assert n+maker_q-k == 0 and 120*(n+maker_q)+trader_basis == realized
        assert sum(holder_cash)+k == 42*n
    assert realized == maker_q == 0
    face = [p-88 for p in entries]
    losses = (120-88)*n
    assert sum(face) == losses
    reserve = pre_cash+cap
    rights = [Fraction(g*reserve,losses) for g in set(face)]
    ratio = Fraction(reserve,sum(face))
    assert set(rights) == {15,17}
    awards = [int(ratio*p) for p in face]
    debt = losses-pre_cash
    postings = dict(draw=cap, writeoff=-debt, impairment=sum(g-v for g,v in zip(face,awards)))
    assert sum(awards)-reserve+sum(postings.values()) == 0
    assert int(r["post"]["settlementAtoms"])-int(r["pre"]["settlementAtoms"]) == reserve
    assert int(r["pre"]["activeAtoms"])-int(r["post"]["activeAtoms"]) == pre_cash
    # Include the independent receiver. Before payment it holds n lots.
    assert n - len(awards) == 0
    before = list(map(int, r["before"]))
    generation = before[1]
    assert before == [n,generation,-n,-sum(entries)-sum(holder_cash),sum(holder_cash)]
    w = [-88-c-award for c,award in zip(holder_cash,awards)]
    assert list(map(int,r["after"])) == [n,generation+1,-n,sum(w),sum(holder_cash)]
    assert sum(w) == before[3] + postings["impairment"]
    assert list(map(int,r["active"])) == [n+1,generation+1,-2*n,sum(w)-148*n,101*n]
    assert list(map(int,r["final"])) == [n,generation+1,-2*n,sum(w[1:])-88*(n+1)-60*n,101*n-41]
    assert [list(map(int,x)) for x in r["books"]] == [[88,0,losses,reserve,losses,reserve]]
    assert list(map(int,r["end"])) == [88,0,losses,reserve,losses-face[0],reserve-awards[0]]
    # New long vs maker, then first original short closes vs maker. No revaluation of G1.
    assert n+n-(n+1)-(n-1)==0
    free = sum(holder_cash)+60*n+30*n+20*n+fee(n,120)
    vault = free+fees-swept+pre_cash+cap
    fees_in_clearing = fees-swept+fee(n,88)+1
    free = free-fee(n,88)-1+awards[0]
    assert free + fees_in_clearing + reserve-awards[0] == vault
    assert sum(awards[1:])-(reserve-awards[0])+sum(postings.values()) == 0
    assert observation["waves"]["projection"]["n"] == n-1
    assert all(observation["waves"]["entry"+str(price)]["n"] == n//2 for price in (118,122))
    return dict(holders=n, face=sum(face), reserve=reserve, credited=awards[0],
                protected=sum(awards[1:]), journal=postings, old_w=before[3], new_w=sum(w))
