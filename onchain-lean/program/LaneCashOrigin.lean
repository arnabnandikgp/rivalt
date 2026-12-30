import LaneCashPast

namespace Program.LaneCashOrigin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money)
open LaneCashProvisional (Shape)
open LaneCashPrior (origin orders)
open Governance (Env)
open TickMemberFunds (allowed)
open TickMemberWeight (member Words)
open TickMemberImage (Inputs)
open WideMemory (value Fits)
open WideDivide (pack)
open LaneCashPast (sound)
open LaneCashMemberWords (qty)
open TickMemberFrame (Separate)
open LaneCashFields (priorBound)
variable {s : SvmState} {ctx ip r b layout c f q : Ptr} {a : Accounts} {rows : List Raw} {e : Env}

structure Source (s : SvmState) (ctx ip r layout : Ptr) (a : Accounts) : Prop where
  shape : Shape a
  position : BytesAt s ip a.position.data
  record : BytesAt s r a.execution.data
  width : (s.readU64 (layout+46)).toNat = LaneCashPrior.width a
  room : 96 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  apart : ctx.toNat+472 ≤ ip.toNat
  after : ip.toNat+157 ≤ r.toNat

def sized (a : Accounts) := orders a = false → (origin a).q ≠ 0 →
  0 < LaneCashPrior.width a ∧ LaneCashPrior.width a ≤ 10^15

theorem size (prior : LaneCashPrior.valid e a rows) : sized a := by
  intro off live
  obtain ⟨lo,hi,_⟩ := LaneCashPrior.live prior off live
  exact ⟨lo,hi⟩

theorem funds (h : Source s ctx ip r layout a) (ok : sound a) :
    allowed (s.readU64 (ip+45)) (s.readU64 (ip+149)) :=
  (TickMemberFunds.exact ..).mp ((LaneCashPast.funds h.position h.shape).mpr ok.2)

theorem original (h : Source s ctx ip r layout a) :
    member (Venue.Release.leg a.position) (s.readU64 (ip+45)) (s.readU64 (ip+149)) = origin a := by
  have len := h.shape.position
  have c : (s.readU64 (ip+45)).toNat = (money a).cash := read64 h.position 45 (by omega)
  have f : (s.readU64 (ip+149)).toNat = (money a).fraction := read64 h.position 149 (by omega)
  rw [member,c,f];rfl

theorem words (h : Source s ctx ip r layout a) :
    Separate s ip (ip+81) ∧ Words s (ctx+240) ip (ip+81) (Venue.Release.leg a.position) := by
  have above := h.below
  have sep := h.apart
  have endAt := h.after
  have cap := r.toNat_lt
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have pos (i : Nat) (hi : i ≤ 113) :
      (ip+UInt64.ofNat i).toNat = ip.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have b : (ip+65).toNat = ip.toNat+65 := pos 65 (by decide)
  have c : (ip+81).toNat = ip.toNat+81 := pos 81 (by decide)
  have tr : (ip+81+16).toNat = ip.toNat+97 := by rw [UInt64.add_assoc];exact pos 97 (by decide)
  have fu : (ip+81+32).toNat = ip.toNat+113 := by rw [UInt64.add_assoc];exact pos 113 (by decide)
  have len := h.shape.position
  have data (i : Nat) (hi : i ≤ 113) :
      value s (ip+UInt64.ofNat i) = pack (RiskWire.signed a.position.data i 16) :=
    CollectPending.packed s _ (FundSigned.decode h.position i (by omega))
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,
    ⟨⟨by unfold Fits;omega,by omega,data 65 (by decide)⟩,
    ⟨by unfold Fits;omega,by omega,data 81 (by decide)⟩,⟨by unfold Fits;omega,by omega,?_⟩,
    ⟨by unfold Fits;omega,by omega,?_⟩⟩⟩
  · rw [UInt64.add_assoc];exact data 97 (by decide)
  · rw [UInt64.add_assoc];exact data 113 (by decide)

theorem inputs (h : Source s ctx ip r layout a) (ok : sound a) (wd : sized a) :
    Inputs s (ctx+240) ip (ip+81) (s.readU64 (layout+46)) (s.readU64 (ip+149))
      (Venue.Release.leg a.position) (orders a) := by
  have above := h.below
  have sep := h.apart
  have endAt := h.after
  have cap := r.toNat_lt
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  obtain ⟨q,num,_⟩ := qty _ h.shape.position h.position
  refine ⟨⟨h.room,by omega,by omega⟩,by omega,by omega,rfl,q,num,?_⟩
  intro off live
  have bound := priorBound ok.1
  exact ⟨(words h).1,(words h).2,⟨by omega,bound.2⟩,by rw [h.width];exact wd off live,bound.1⟩

end Program.LaneCashOrigin
