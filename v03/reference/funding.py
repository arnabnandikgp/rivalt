"""Independent rational premium integration and boundary-holder allocation."""
from fractions import Fraction
from random import Random
from ledger import Ledger, SCALE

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
