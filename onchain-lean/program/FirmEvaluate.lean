import FirmSides

namespace Program.FirmEvaluate
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FirmDecode MakerRegionInput
variable {s : SvmState} {p len b : Ptr} {x : Bytes}

open FirmCounts

open FirmLengths (ready values)
open FirmKind (family)
open FirmSurface (scan)

open FirmSides

def edges (t : FirmInterval.Terms) : Option (Nat × Nat) := do
  let bid ← scan (t.family == 1) 0 0 t.bids
  let ask ← scan (t.family == 1) 0 0 t.asks
  guard (bid+1+ask ≤ 1000000000)
  return (bid+1,1000000000-ask)

theorem plan (im : BytesAt s p x) (fit : ready x) :
    readBounds (x.drop 56) =
      if sizes (x.drop 56) ∧ FirmKind.ok s p then edges (unpack (x.drop 56)) else none := by
  have width : 83 ≤ x.length := (values im fit).2.2.2
  have header := FirmKind.header im width
  by_cases ok : sizes (x.drop 56) ∧ FirmKind.ok s p
  · have h := header.mpr ok
    rw [ite_eq_left ok,readBounds]
    simp only [ready,List.length_drop] at fit
    simp [fit,ok.1.2.1,ok.1.2.2,FirmInterval.bounds,h,guard,edges]
  · rw [ite_eq_right ok]
    cases test : readBounds (x.drop 56) with
    | none => rfl
    | some pair =>
      obtain ⟨lo,hi⟩ := pair
      exact False.elim (ok (header.mp (FirmInterval.parts (FirmDecode.fit test).2.2.2).1))

def compareSides (s : SvmState) (p : Ptr) (rest : Ptr → Ptr → SolanaM Unit) : SolanaM Unit := do
  let bid ← bidOp s p
  let ask ← askOp s p
  SolanaM.require (bid+1+ask <= 1000000000) 6014
  rest (bid+1) (1000000000-ask)

def run (s : SvmState) (rest : Ptr → Ptr → SolanaM Unit) :
    Option (Nat × Nat) → SvmStep Unit
  | some (lo,hi) => rest (UInt64.ofNat lo) (UInt64.ofNat hi) s
  | none => .err 6014 s

theorem stop {α β : Type} {op : SolanaM α} {err : Ptr} (h : op s = .err err s)
    (rest : α → SolanaM β) : (op >>= rest) s = .err err s := by
  simp only [Bind.bind,SolanaM.bind,h]

theorem complete (im : BytesAt s p x) (fit : ready x) (cap : sizes (x.drop 56))
    (rest : Ptr → Ptr → SolanaM Unit) :
    compareSides s p rest s = run s rest (edges (unpack (x.drop 56))) := by
  obtain ⟨buy,sell⟩ := both im fit cap
  rw [compareSides,edges]
  rcases buy with ⟨no,err⟩|⟨bid,left,ok⟩
  · rw [stop err,no];rfl
  rw [MakerClock.bind ok,left]
  rcases sell with ⟨no,err⟩|⟨ask,right,ok⟩
  · rw [stop err,no];rfl
  rw [MakerClock.bind ok,right]
  have ⟨same,low⟩ := sum bid ask (bounded left (by decide)) (bounded right (by decide))
  rw [FirmLengths.testThen]
  simp only [decide_eq_true_eq,same]
  by_cases bounds : bid.toNat+1+ask.toNat ≤ 1000000000
  · rw [ite_eq_left bounds]
    simp [guard,bounds,run]
    have upper : (1000000000-ask).toNat = 1000000000-ask.toNat := by
      have le : ask ≤ 1000000000 := UInt64.le_iff_toNat_le.mpr (by change _ ≤ 1000000000;omega)
      rw [UInt64.toNat_sub_of_le _ _ le];rfl
    rw [← upper,UInt64.ofNat_toNat]
  · rw [ite_eq_right bounds]
    simp [guard,bounds,run]
    rfl

end Program.FirmEvaluate
