import AdlPermitDifference

namespace Program.AdlPermitRemainder
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open WideMemory TickCell
open WideDivide (pack)
open FundSigned (signed)
open TickMemberActive (Fields)
open Venue.Tick (Cell Member)
open TickDelta (Limits)
open CollectSequence (bind)
open AdlPermitExposure (removable subtract)
variable {s t u v : SvmState} {d p m w : Ptr} {x : Member} {c : Cell}
open AdlPermitSubtract (calculate)
open AdlPermitDifference (Image allowed)
open TickCellGuard (direction)

abbrev valid (c : Cell) (x : Member) (gen : Nat) :=
  0 < c.count ∧ c.generation = gen ∧ Venue.Tick.consistent c = true ∧
  (c.q < 0 ↔ x.q < 0) ∧ x.cash ≤ c.cash

def guards (p m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU32 p 0) > 0 && (← loadU64 p 4) == (← loadU64 m 19)) 6023
  Tick.consistent p m
  SolanaM.require (!(← Wide.less (p+44) (m+59))) 6010

def post (d m : Ptr) : SolanaM Unit := do
  Tick.consistent d m
  let _ ← Tick.envelope d
  return ()

theorem parts (d p m : Ptr) (s : SvmState) :
    AdlPermitWitness.residual d p m s = (do
      guards p m
      calculate d p m (s.readU32 p-1)
      post d m : SolanaM Unit) s := by
  simp only [AdlPermitWitness.residual,guards,calculate,AdlPermitSubtract.writeHeader,
    post,GovernRole.assoc]
  rw [bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
    simp only [loadU32,rawLoadU32,UInt64.add_zero]),bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
    simp only [loadU32,rawLoadU32,UInt64.add_zero])]

theorem lot (h : Fields s m x) (limits : Limits x) : signed (value s (m+27)) = x.q := by
  have := limits.size
  rw [h.qty,FundSigned.representable _ (by omega)]

theorem guardTest (h : Fields s m x) (limits : Limits x) (pre : cell s p w = c) :
    guards p m s = .ok () t ↔ valid c x (s.readU64 (m+19)).toNat ∧ t = s := by
  have n : s.readU32 p > 0 ↔ 0 < c.count := by rw [←pre];exact UInt32.lt_iff_toNat_lt
  have g : s.readU64 (p+4) = s.readU64 (m+19) ↔ c.generation = (s.readU64 (m+19)).toNat := by
    rw [←UInt64.toNat_inj,←pre];rfl
  have funds : ¬value s (p+44) < value s (m+59) ↔ x.cash ≤ c.cash := by
    have := limits.funds
    rw [←pre,h.cash]
    simp only [pack,cell]
    omega
  rw [guards,bind (show loadU32 p 0 s = .ok (s.readU32 p) s by
    simp only [loadU32,rawLoadU32,UInt64.add_zero]),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,n,g]
  have rest (u : SvmState) : (do
      Tick.consistent p m
      SolanaM.require (!(← Wide.less (p+44) (m+59))) 6010 : SolanaM Unit) s = .ok () u ↔
      Venue.Tick.consistent c = true ∧ direction c x.q ∧ x.cash ≤ c.cash ∧ u = s := by
    rw [bind_ok_iff,OwnerContext.one]
    simp only [TickCellGuard.consistent _ _ _ _ w,pre,lot h limits]
    constructor
    · rintro ⟨_,⟨ok,dir,rfl⟩,last⟩
      rw [bind (WideOperation.less ..),require_ok_iff,Bool.not_eq_true',decide_eq_false_iff_not,
        funds] at last
      exact ⟨ok,dir,last⟩
    · rintro ⟨ok,dir,cash,rfl⟩
      refine ⟨_,⟨ok,dir,rfl⟩,?_⟩
      rw [bind (WideOperation.less ..),require_ok_iff,Bool.not_eq_true',decide_eq_false_iff_not,funds]
      exact ⟨cash,rfl⟩
  constructor
  · rintro ⟨_,⟨⟨pos,gen⟩,rfl⟩,tail⟩
    obtain ⟨ok,dir,cash,rfl⟩ := (rest _).mp tail
    exact ⟨⟨pos,gen,ok,dir (by omega),cash⟩,rfl⟩
  · rintro ⟨⟨pos,gen,ok,dir,cash⟩,rfl⟩
    exact ⟨_,⟨⟨pos,gen⟩,rfl⟩,(rest _).mpr ⟨ok,fun _ => dir,cash,rfl⟩⟩

theorem asSigned (z : Int) (lo : -(2^127) ≤ z) (hi : z < 2^127) : signed (pack z) = z := by
  unfold signed pack
  split <;> omega

theorem readback (im : Image s t d p c x) (limits : Limits x) (pre : cell s p w = c)
    (ok : valid c x (s.readU64 (m+19)).toNat) (bounded : allowed c x) :
    cell t d w = subtract c x := by
  have fits : -(2^127) ≤ c.q ∧ c.q < 2^127 := by
    have := size s (p+12)
    rw [← pre]
    simp only [cell,signed]
    split <;> omega
  have qty : signed (value t (d+12)) = c.q - x.q := by
    have := limits.size
    have := ok.2.2.2.1
    have := limits.live
    rw [im.qty,asSigned _ (by omega) (by omega)]
  have wt : signed (value t (d+28)) = c.weight - x.weight := by
    rw [im.wt,asSigned _ bounded.1 bounded.2]
  have cash : (value t (d+44) : Int) = c.cash - x.cash := by
    have := limits.funds
    have := ok.2.2.2.2
    have top : c.cash < 2^128 := by
      have := size s (p+44)
      rw [←pre]
      simp only [cell]
      omega
    rw [im.cash]
    unfold pack
    omega
  have num : (s.readU32 p).toNat = c.count := congrArg Cell.count pre
  have pos := ok.1
  have n : (t.readU32 d).toNat = c.count-1 := by
    rw [im.count,UInt32.toNat_sub_of_le _ _ (UInt32.le_iff_toNat_le.mpr (by
      rw [UInt32.toNat_one];omega)),UInt32.toNat_one,num]
  have gen : (t.readU64 (d+4)).toNat = c.generation := by rw [im.gen];exact congrArg Cell.generation pre
  have wh : (w.toNat : Int) = c.whole := congrArg Cell.whole pre
  simp only [cell,subtract,n,gen,wh,qty,wt,cash]

end Program.AdlPermitRemainder
