import CancelPriorStart

namespace Program.CancelPriorSigned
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
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelPriorReceipt (Accepted)
open CancelIsolatedSelection (Chosen)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 920 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (op : load p len xs (stamp u) = .ok i v)
include h got mode room svc op

theorem selected :
    Selected s u v p xs e i ∧ 808 ≤ v.stackSp.toNat ∧
    CancelEntry.run corrected p height s =
      (before p (base v) xs i >>= fun _ =>
        finish corrected packed p len tail i xs e s u (base v)) (state v u p len xs i) := by
  have hit := CancelEntryAccount.loaded h got (by omega) svc op
  have lev := hit.frame.level
  exact ⟨hit,by omega,(CancelEntryAccount.enter h got (by omega) svc mode op).trans
    CancelPriorStart.enter⟩

theorem pending (live : 0 < CancelMovementSlot.count (position s p xs i)) :
    CancelEntry.run corrected p height s = .ok () post ↔
    Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout ∧
    ∃ z, before p (base v) xs i (state v u p len xs i) = .ok () z ∧
      PlacementMemberKeep.Local (state v u p len xs i) z (base v)
        (LaneCashLeg.spent (state v u p len xs i) (dataPtr (cursor p xs i))) ∧
      z.readU8 (base v+240) = 2 ∧
      finish corrected packed p len tail i xs e s u (base v) z = .ok () post := by
  obtain ⟨sel,space,eq⟩ := selected (corrected:=corrected) h got mode room svc op
  have bank := CancelPriorBank.bank got sel space
  rw [eq,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨z,first,last⟩
    obtain ⟨good,fr,tag⟩ := CancelPriorReceipt.receipt bank live first
    exact ⟨good,z,first,fr,tag,last⟩
  · rintro ⟨_,z,first,_,_,last⟩
    exact ⟨z,first,last⟩

theorem denied (live : 0 < CancelMovementSlot.count (position s p xs i))
    (bad : ¬Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout) :
    ∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  exact bad ((pending h got mode room svc op live).mp ok).1

theorem kept (suffix : Tail xs keys) (ok : CancelEntry.run corrected p height s = .ok () post) :
    ∃ z, before p (base v) xs i (state v u p len xs i) = .ok () z ∧
      BytesAt z (dataPtr (cursor p xs i)) (position s p xs i).data ∧
      traceOf z = traceOf s ∧
      finish corrected packed p len tail i xs e s u (base v) z = .ok () post := by
  obtain ⟨sel,space,eq⟩ := selected (corrected:=corrected) h got mode room svc op
  rw [eq,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨z,first,last⟩ := ok
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  have view := CancelPriorBank.view got sel space h suffix chosen
  obtain ⟨_,keep,im⟩ := CancelPriorReceipt.unchanged (CancelPriorBank.bank got sel space) view first
  have init := (CancelPriorBank.started got sel space).1
  exact ⟨z,first,im,keep.quiet.trans
    (init.trace.trans (sel.frame.trace.trans got.fixed.bank.frame.trace)),last⟩

end Program.CancelPriorSigned
