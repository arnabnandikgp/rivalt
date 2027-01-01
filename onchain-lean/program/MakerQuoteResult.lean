import MakerQuoteInput

namespace Program.MakerQuoteResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order order base capacity response cost)
open MakerQuoteInput (Input Values)
open MakerQuoteReady (Admitted)
open MakerRegionInput (ptr)
open MakerQuoteReply (Returned)
variable {s : SvmState} {p a ix side lots inv used anchor : Ptr} {b r : Raw} {msg : Bytes}

def Matches (s : SvmState) (b r : Raw) (msg : Bytes) (step : SvmStep Unit) :=
  if MakerQuoteRule.valid b.data (order msg r) then
    ∃ post, step = .ok () post ∧ Returned s post (response msg b r)
  else step = .err 6004 s

def finish (shape ladder a ix side lots inv used anchor avail : Ptr) : SolanaM Unit := do
  let target ← loadU64 shape 3
  let x := if side == 0 then 200000000+target-inv else 200000000+inv-target
  let amount ← MakerQuoteMath.gross ladder used lots x shape side anchor
  MakerQuote.respond ix (← loadU64 a 50) amount (avail-lots) anchor

variable (h : Input s p a ix b r msg)
  (v : Values (order msg r) side lots inv used anchor)
  (ready : Admitted b.data (order msg r))

include h v ready in
theorem complete :
    Matches s b r msg
      (finish (ptr p 190) (ptr p (base (order msg r))) a ix side lots inv used anchor
        (UInt64.ofNat (capacity b.data (order msg r))) s) := by
  let o := order msg r
  have prior : UInt64.ofNat o.consumed = used := by rw [← v.usedEq,UInt64.ofNat_toNat]
  have qty : UInt64.ofNat o.lots = lots := by rw [← v.lotsEq,UInt64.ofNat_toNat]
  have gross := MakerQuoteGross.complete h.book ready v.sideEq v.anchorEq
  rw [MakerQuoteGross.run,prior,qty] at gross
  have target : loadU64 (ptr p 190) 3 s = .ok (s.readU64 (ptr p 190+3)) s := rfl
  have seq : loadU64 a 50 s = .ok (s.readU64 (a+50)) s := rfl
  rw [finish,MakerClock.bind target,MakerQuoteInput.distance h v ready,Matches]
  by_cases yes : MakerQuoteRule.valid b.data o = true
  case neg =>
    rw [ite_eq_right yes] at gross
    rw [MakerQuoteGross.stop gross,ite_eq_right yes]
  rw [ite_eq_left yes] at gross
  rw [MakerClock.bind gross,MakerClock.bind seq,ite_eq_left yes]
  obtain ⟨t,op,out⟩ := MakerQuoteReply.run h.args h.width h.room (s.readU64 (a+50))
    (UInt64.ofNat (cost b.data o o.lots).toNat) (UInt64.ofNat (capacity b.data o)-lots) anchor
  refine ⟨t,op,?_⟩
  have size := h.priceSize
  have number : (s.readU64 (a+50)).toNat = Wire.read r.data 50 8 := read64 h.price 50 (by omega)
  have pos := ready.positive
  have cap := ready.room
  have room := MakerQuoteReady.room ready
  have limit : capacity b.data o ≤ 100000000 := by
    rw [MakerQuoteRoom.exact]
    have depth : MakerShape.depth b.data (base o) (MakerQuoteLot.count b.data o) ≤ 100000000 := room.2
    omega
  have cb : (UInt64.ofNat (capacity b.data o)).toNat = capacity b.data o := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have le : lots ≤ UInt64.ofNat (capacity b.data o) :=
    UInt64.le_iff_toNat_le.mpr (by rw [cb,v.lotsEq];exact cap)
  have max := (MakerQuoteTotal.quote yes).2.2
  have fit : (cost b.data o o.lots).toNat < 2^64 := by
    have ok : o.lots ≤ capacity b.data o := cap
    omega
  rw [MakerQuoteReply.reply,number,UInt64.toNat_sub_of_le _ _ le,cb,v.lotsEq,v.anchorEq,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit] at out
  exact out

end Program.MakerQuoteResult
