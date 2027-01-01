import CancelRenewInput

namespace Program.CancelRenewPrefix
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
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


open CancelSoloRule (Request Eligible)
open CancelSoloLaunch (Ready Service)
open CancelFinishBranch (assess required)
open PlacementMemberKeep (Local)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys} {dom pid first num clock : Ptr}
open CancelSoloInput (request Canonical)
open CancelFinishBoth (Check)
open CancelSoloTrack (marked)
open CancelFinishInput (row)
open CancelFinishRelease (Written rev)
open CancelFinishBranch (available)
open CancelFinishCommit (posted)
open CancelCrossReleaseRule (debit)
open CancelRenewTable (Edit serialized)
open CancelRenewInput (Context)
open CancelSoloBranch (visits)
variable {used : List Key} {a r l : Ptr} {ip rec layout : Raw}

theorem pointers (h : Pointers s ctx pid first num i)
    (hi : ctx.toNat+424 ≤ 0x400000000)
    (prior : Local s z ctx n) (keeper : CollectView.Effect z w ctx m) :
    w.readU64 ctx = pid ∧ w.readU64 (ctx+152) = first := by
  have lo := h.stack
  have lev := prior.level
  rw [lo] at lev
  have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  refine ⟨Eq.trans ?_ h.program,Eq.trans ?_ h.start⟩
  · apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (keeper.keep j (by omega) (.inl (by omega))).trans
      (prior.keep j (by rw [lo];omega) (.inl (by omega)))
  · apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (keeper.keep j (by omega) (.inr (by omega))).trans
      (prior.keep j (by rw [lo];omega) (.inl (by omega)))

variable (got : Reached s t u p len height tail xs e packed) (sel : Selected s u v p xs e i)
    (room : 1552 ≤ (stamp u).stackSp.toNat)
    (pending : 0 < CancelMovementSlot.count (position s p xs i))
    (op : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (cost : m ≤ 336) (keeper : CollectView.Effect z w (base v) m)
include got sel room pending op cost keeper

theorem prefixFrame :
    (∃ n, Frame v w n) ∧ 632 ≤ w.stackSp.toNat ∧
      w.readU64 (base v) = OwnerPair.program p xs len ∧
      w.readU64 (base v+152) = accPtr p xs 7 := by
  have level := sel.frame.level
  obtain ⟨alloc,ptrs⟩ := CancelPriorBank.started got sel (by omega)
  have bank := CancelPriorBank.bank got sel (by omega)
  obtain ⟨_,prior,_⟩ := CancelPriorReceipt.receipt bank pending op
  have full := CancelFinishInput.raised alloc ptrs.stack
    (PlacementMemberKeep.below prior bank.low)
  have step := prior.level
  have start := alloc.level
  have endAt := keeper.level
  have bound := CancelPriorGate.cost (state v u p len xs i) (dataPtr (cursor p xs i))
  have offset : (base v).toNat + 424 = v.stackSp.toNat := start
  exact ⟨⟨_,CancelFinishWindow.extend full keeper (by omega)⟩,by omega,
    pointers ptrs bank.limit prior keeper⟩

end Program.CancelRenewPrefix
