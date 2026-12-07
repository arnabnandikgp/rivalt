"""Arithmetic oracle. All balance sheet values use the smallest accounting unit."""
from dataclasses import dataclass
from fractions import Fraction

@dataclass(frozen=True)
class Sheet:
    wallet: int
    pending_deposits: int
    unallocated_donations: int
    payable_redemptions: int
    root_cash: int
    lane_cash: int
    # Only the registered owner's actual normalized residuals. No second count of token custody.
    funded_fraction: int
    q: int
    basis: int
    checkpoint: int
    trading: int
    funding: int
    mark: int
    index: int
    reserved: int = 0
    held: bool = False

    def idle(self):
        free=self.wallet-self.pending_deposits-self.unallocated_donations-self.payable_redemptions
        if min(free,self.pending_deposits,self.unallocated_donations,self.payable_redemptions,self.root_cash,self.lane_cash,self.funded_fraction,self.reserved)<0:
            raise ValueError("invalid or overlapping funded allocations")
        return free

    def funded(self):
        return self.idle()+self.root_cash+self.lane_cash+self.funded_fraction

    def marked_claim(self):
        return self.trading+self.funding+self.q*self.mark-self.basis+self.checkpoint-self.q*self.index

    def face_nav(self):
        return self.funded()+self.marked_claim()

    def ordinary_checkpoint(self):
        return not (self.held or self.q or self.basis or self.checkpoint or self.trading or self.funding or self.reserved)

    def immediately_redeemable(self):
        # Conservative issuance/redemption candidate. Release from clearing must land first.
        return self.idle()


def discounted_nav_interval(sheet):
    # Diagnostic face and zero-recovery bounds for the individually positive *net* claim.
    # Neither bound authorizes an ordinary subscription in the presence of default.
    claim=sheet.marked_claim()
    return sheet.funded()+min(claim,0), sheet.face_nav()


def checkpoint_payout(cash,old_shares,requested_shares):
    if cash<0 or old_shares<=0 or not 0<=requested_shares<=old_shares:
        raise ValueError("invalid checkpoint")
    return Fraction(cash*requested_shares,old_shares)


if __name__=="__main__":
    # Wallet 60 includes 5 pending, 3 unsolicited and 2 already allocated.
    # Cash on margin and lane is distinct, and reservations constrain spending only.
    sheet=Sheet(60,5,3,2,20,30,0,-1,-100,0,5,-2,98,1,5)
    assert (sheet.funded(),sheet.marked_claim(),sheet.face_nav(),sheet.immediately_redeemable())==(100,6,106,50)
    assert not sheet.ordinary_checkpoint()
    claim=Sheet(1000,0,0,0,0,0,0,0,0,0,0,4,1000,0,held=True)
    assert discounted_nav_interval(claim)==(1000,1004) and not claim.ordinary_checkpoint()
    # Incoming deposit is priced only after the common 4-unit cost is recognized.
    assert checkpoint_payout(96,2,1)==48
    print("funded=100, marked NAV=106, immediately redeemable=50; post-unwind NAV/share=48")
