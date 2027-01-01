import CancelPriorSetup

namespace Program.CancelPriorBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CancelIsolatedResult (slot)
open CollectView (View)

def state (v u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  staged v (accPtr p xs 1) (OwnerPair.program p xs len) (accPtr p xs 7) (count xs) (ptr u) i

def Context (s w : SvmState) (ctx p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  CancelPriorInput.Input w ctx (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i))
    (dataPtr (accPtr p xs 3)) (position s p xs i) (rows s p xs).exec (rows s p xs).layout

variable (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i) (room : 808 ≤ v.stackSp.toNat)
include got sel room

theorem started :
    Frame v (state v u p len xs i) 424 ∧
    Pointers (state v u p len xs i) (base v) (OwnerPair.program p xs len)
      (accPtr p xs 7) (count xs) (1 <<< i) := by
  have prior := got.fixed.bank.frame.level
  have bound : s.stackSp.toNat ≤ 0x400000000 := got.fixed.bank.input.low
  have alloc := sel.frame.level
  have rd := got.fixed.lookup.clock
  exact CancelPriorSetup.frame (by omega) (by omega) (by rw [← rd.level];omega) rd.fit

theorem bank :
    Context s (state v u p len xs i) (base v) p xs i := by
  obtain ⟨start,ptrs⟩ := started got sel room
  have fixed := got.fixed.bank.input
  have initial := CancelGateInput.images fixed
  have above : s.stackSp.toNat ≤ 0x400000000 := fixed.low
  have previous := compose got.fixed.bank.frame sel.frame
  have full := compose previous start
  have pre := previous.level
  have level := start.level
  have top : (base v).toNat+424 = v.stackSp.toNat := level
  have endAt := BankSpan.bounds fixed.wire (BankTable.member sel.hit.1) sel.hit.2.1
  refine ⟨(after sel.loaded.view start).bytes,sel.loaded.header.2.2.2.1,
    (after initial.exec full).bytes,initial.execSize,(after initial.layout full).bytes,initial.layoutSize,
    ?_,CancelEntryBounds.low 5 (by decide) fixed,CancelEntryBounds.low 3 (by decide) fixed,
    by omega,Nat.le_refl _,by omega⟩
  rw [cursor,endAt.data]
  exact Nat.le_trans endAt.base (Nat.le_add_right ..)

theorem view (h : CancelGateRaw.Runtime s p xs len e) (suffix : Tail xs keys)
    (chosen : CancelIsolatedSelection.Chosen s p xs e i) :
    View (state v u p len xs i) (base v) (rest s p xs) [target s p xs] := by
  obtain ⟨start,ptrs⟩ := started got sel room
  have full := compose got.fixed.bank.frame (compose sel.frame start)
  have size := got.fixed.bank.remaining
  have limit := got.fixed.bank.cap
  have many := got.fixed.bank.input.many
  have high := (bank got sel room).limit
  have tail : CancelIsolatedSelection.Tail xs keys := ⟨suffix.canonical,suffix.original⟩
  refine ⟨Nat.le_refl _,by omega,?_,?_,?_,CancelIsolatedSelection.unique tail many,?_,?_⟩
  · rw [ptrs.start]
    exact CancelWalkBank.table h suffix full (by decide) (by omega)
  · rw [ptrs.count,CancelIsolatedIndex.length,size]
  · rw [CancelIsolatedIndex.length];omega
  · rw [ptrs.used]
    have track := CancelIsolatedSelection.tracked tail got.fixed.bank.gate.2 chosen (CollectTracked.empty _)
    rwa [show (0:Ptr) ||| (1 <<< i) = 1 <<< i by simp] at track
  · intro k member
    obtain rfl := List.mem_singleton.mp member
    exact ⟨_,RiskWire.lookup_bound chosen.1⟩

end Program.CancelPriorBank
