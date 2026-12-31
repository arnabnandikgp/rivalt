import PlacementSeekWindow

namespace Program.PlacementSeekSelect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open PlacementBankTail (count)
open PlacementSeekMask
open CollectLookup (mark)
variable {ctx out bound : Ptr}

/-- Only the missing-key code and the final cursor window differ. -/
def select (ctx q code bound : Ptr) : SolanaM Ptr := do
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start q n
  SolanaM.require (left > 0 && left <= n) code
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  inputAddr (← Input.skipAccounts start i) bound

structure Context (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (used : Nat) : Prop where
  bank : BankObserved.Input s p xs len
  frame : Frame s t used
  many : 10 ≤ xs.length
  cap : xs.length ≤ 74
  size : t.readU64 (ctx+24) = count xs
  start : t.readU64 (ctx+152) = accPtr p xs 10
  below : ctx.toNat+40 ≤ s.stackSp.toNat
  prior : Original xs (t.readU64 (ctx+32))

def Found (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx out : Ptr) (k : Key) :=
  (∃ j, AtKey s p xs k j ∧ out = accPtr p xs (10+j.toNat) ∧ u = mark t ctx j) ∧
  Original xs (u.readU64 (ctx+32))

variable (h : Context s t p xs len ctx used) (target : KeyAt t q k)
include h target

theorem selected {code : Ptr} (ok : select ctx q code bound t = .ok out u) :
    Found s t u p xs ctx out k := by
  have size : loadU64 ctx 24 t = .ok (count xs) t := by rw [← h.size];rfl
  have start : loadU64 ctx 152 t = .ok (accPtr p xs 10) t := by rw [← h.start];rfl
  rw [select,CollectSequence.bind size,CollectSequence.bind start,bind_ok_iff] at ok
  obtain ⟨r,v,seek,tail⟩ := ok
  rw [bind_ok_iff,OwnerContext.one] at tail
  obtain ⟨w,check,step⟩ := tail
  rw [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq] at check
  have nz : r ≠ 0 := by
    intro eq
    have pos := UInt64.lt_iff_toNat_lt.mp check.1.1
    rw [eq] at pos
    exact Nat.lt_irrefl _ pos
  obtain ⟨same,hit⟩ := PlacementSeekMask.selected h.bank h.frame h.many target nz seek
  have done := check.2
  subst w v
  let idx := count xs-r
  have read : loadU64 ctx 32 t = .ok (t.readU64 (ctx+32)) t := rfl
  have write : storeU64 ctx 32 ((t.readU64 (ctx+32)) ||| (1 <<< idx)) t =
      .ok () (mark t ctx idx) := rfl
  rw [CollectSequence.bind read,CollectSequence.bind write] at step
  obtain ⟨cursor,final⟩ := PlacementSeekWindow.window (bound:=bound) h.bank h.frame hit.1 h.below step
  refine ⟨⟨idx,hit,cursor,final⟩,?_⟩
  rw [final,mark,SvmState.readU64_writeU64_same]
  exact add h.prior hit h.cap

theorem risk (ok : CollectLookup.select ctx q t = .ok out u) :
    Found s t u p xs ctx out k :=
  selected (code:=6027) (bound:=331) h target ok

theorem tick (ok : TickSelect.findPage ctx q t = .ok out u) :
    Found s t u p xs ctx out k :=
  selected (code:=6022) (bound:=4481) h target ok

end Program.PlacementSeekSelect
