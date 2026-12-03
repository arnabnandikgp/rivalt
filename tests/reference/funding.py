"""Independent rational premium integration and boundary-holder allocation."""
from fractions import Fraction
from random import Random
from ledger import Ledger, Rejected, SCALE

RATE = 10**21
FINE = 10**6


def integrated(segments, stop, hold):
    """Clip accepted observations to the earlier of the next report, hold expiry, or boundary."""
    covered = 0
    integral = Fraction(0)
    for i, (time, oracle, bid, ask) in enumerate(segments):
        end = min(stop, time + hold, segments[i+1][0] if i+1 < len(segments) else stop)
        duration = max(0,end-time)
        premium = Fraction(max(bid-oracle,0)-max(oracle-ask,0),oracle)
        integral += duration * Fraction(int(premium*RATE), RATE)
        covered += duration
    return integral, covered


def fine_increment(integral, covered, boundary, duration, cap):
    hourly = integral / (8 * covered)
    limit = Fraction(cap,10_000)
    rate = min(limit, max(-limit,hourly))
    exact = boundary * rate * Fraction(duration, 3600) * FINE
    return int(exact), exact-int(exact)


def holder_scenario():
    w=Ledger({0:100})
    for who in ("A","B","short"): w.apply("deposit",who,1000)
    q=10_000_000
    w.apply("fill","A","short",0,q,100,0)
    for epoch in (1,2):
        # Twelve seconds per minute have a four-subatom impact premium,
        # the other 48 seconds have five. No sample is held across the boundary.
        reports=[(time,100,104 if time%60==0 else 105,106)
                 for minute in range(60) for time in (minute*60,minute*60+12)]
        integral, covered=integrated(reports,3600,60)
        delta, residual=fine_increment(integral,covered,100,3600,10000)
        assert (delta,residual)==(600000,0)
        w.apply("mark",0,100,Fraction(epoch*delta,FINE))
        if epoch==1: w.apply("fill","B","A",0,q,100,0)
    for who in ("A","B","short"): w.apply("checkpoint",who,0)
    return [Fraction(w.accounts[who].legs[0].funding,SCALE) for who in ("A","B","short")]


def differential_cases(seed):
    rng=Random(1937+seed)
    rows=[]
    for _ in range(24):
        duration=rng.choice([60,300,3600])
        covered=rng.randint((4*duration+4)//5,duration)
        rate=rng.randint(-RATE,RATE)
        integral=rate*covered+rng.randrange(covered)
        cap=rng.choice([0,1,25,1000,10000])
        price=rng.choice([1,100,10**15,rng.randint(1,10**15)])
        ticks,remainder=fine_increment(Fraction(integral,RATE),covered,price,duration,cap)
        cmd=f"epoch {price} {integral} {covered} {duration} {cap}"
        rows.append((cmd,(ticks,remainder)))
    return rows


def funding_payment(index_ticks):
    """Reproduce PAY04 in rational quote subatoms at the observed funding index."""
    w = Ledger({0: 100 * SCALE})
    lots = 2000
    index = Fraction(index_ticks, FINE)
    w.apply("create_isolated", "maker", 0)
    w.apply("deposit", "maker", lots * 500)
    w.apply("deposit", "long", lots * 50)
    w.apply("fill", "long", "maker", 0, lots, 110 * SCALE, 2)
    w.apply("mark", 0, 120 * SCALE, index)
    w.apply("withdraw", "long", 1)

    def reject(amount):
        try:
            w.apply("pay", "maker", 0, amount, amount)
        except Rejected:
            return
        raise AssertionError("ineligible funding payment passed")

    def ticks(value):
        converted = Fraction(value) * FINE
        assert converted.denominator == 1
        return str(int(converted))

    def state():
        maker = w.accounts["maker"]
        leg = maker.legs[0]
        m = w.markets[0]
        return dict(q=str(leg.lots), basis=ticks(leg.lots * leg.entry),
                    checkpoint=ticks(leg.lots * leg.checkpoint),
                    trading=ticks(leg.trading), funding=ticks(leg.funding),
                    cash=str(maker.cash), pool=ticks(m.pool * SCALE + m.pool_fraction),
                    dust=ticks(m.dust), long_cash=str(w.accounts["long"].cash))

    reject(1)
    w.apply("mark", 0, 109 * SCALE, index)
    w.apply("pay", "maker", 0, 0, 0)
    checked = state()
    w.apply("mark", 0, 110 * SCALE + 2000, index)
    leg = w.accounts["maker"].legs[0]
    eligible = (leg.claim(w.markets[0]) // SCALE)
    assert eligible > 0
    reject(eligible + 1)
    w.apply("pay", "maker", 0, eligible, eligible)
    reject(1)
    return dict(checked=checked, paid=state(), atoms=str(eligible))


if __name__ == "__main__":
    import argparse
    import json
    parser = argparse.ArgumentParser(description="Replay funding payment at the finalized index in fine ticks")
    parser.add_argument("index_ticks", type=int)
    print(json.dumps(funding_payment(parser.parse_args().index_ticks)))
