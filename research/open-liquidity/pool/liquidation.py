"""A pooled maker is taken over under the unchanged clearing reference rules."""
import json
import sys
from fractions import Fraction
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tests/reference"))
from ledger import Ledger, SCALE

def run():
    book = Ledger({0: 100*SCALE})
    for account, cash in (("pool-owner",10),("trader",100),("backer",600)):
        book.apply("deposit",account,cash)
    book.apply("configure_exposure_budget",0,4,0)
    book.apply("commit_backstop","backer","backer","receiver",0,600,2,0,10)
    book.apply("commit_maker_lane","pool-owner","pool-owner","pool",0,10,1,0)
    book.apply("fill","trader","pool",0,-1,100*SCALE,2)
    book.apply("mark",0,906*SCALE//10,0)
    eq,surplus,*_=book.health("pool")
    assert eq==3*SCALE//5 and surplus<0
    book.apply("takeover",0,"pool","receiver")
    book.audit()
    assert book.accounts["pool"].legs[0].lots==0
    assert book.accounts["receiver"].legs[0].lots==1
    assert book.lane_fractions["pool"]==eq and book.accounts["pool"].cash==0
    # 5 shares per depositor out of 10. Both still own the same fraction after foreclosure.
    each=Fraction(eq,2*SCALE)
    assert each==Fraction(3,10)
    book.apply("retire_maker_lane","pool-owner","pool")
    book.audit()
    assert book.residual_fractions["pool-owner"]==eq
    return dict(evidence="independent clearing reference, whole LP custody unchanged",
                originalAtoms=10,mark="90.6",fundedAfterTakeover="0.6",cashReleasedInWholeAtoms=0,
                positionLotsAfterTakeover=0,receiverLots=1,oldShares=[5,5],
                fundedBeneficialAtoms=[str(each),str(each)],remainingOwner="pool-owner",
                limit="Paying clearing-internal fractions through an external LP escrow requires a qualified bridge or preservation of the original beneficial rights.")
if __name__=="__main__":
    print(json.dumps(run(),indent=2))
