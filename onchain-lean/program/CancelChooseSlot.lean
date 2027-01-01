import CancelSealFull

namespace Program.CancelChooseSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open MakerClock (stamp)
open CancelEntryReached (Reached)
open PlacementContext (base)
variable {s t u v : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key}
variable {i : Ptr} {corrected packed : Bool}
open CollectSequence (refused)
open CancelEntryAccount (Selected)
open CancelIsolatedBank (load)
open CancelWalkBank (Tail)
variable {post : SvmState}
open CancelSoloLaunch (Service)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys}
variable {ma : Raw}
open CancelSoloSigned (ReachedService)
open CancelRenewSigned (Required PageService priorKeys)
open CancelSealPage (original)
variable {supplyFn : Ptr → RiskWire.Keys}
open CancelSealFull (Receipt)

def Services (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (supply : Ptr → RiskWire.Keys) (corrected packed : Bool) :=
  ∀ i v, load p len xs (stamp u) = .ok i v →
    ReachedService s u v p len i xs e (supply i) corrected packed ∧
    PageService s u v p len i xs e corrected packed

def Permitted (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (supply : Ptr → RiskWire.Keys) (corrected packed : Bool) :=
  ∃ i, Chosen s p xs e i ∧ Required s p len i xs e (supply i) corrected packed

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
    (room : 1784 ≤ (stamp u).stackSp.toNat)
    (svc : CancelIsolatedBank.Service s (stamp u) p len xs e)
    (suffix : Tail xs keys)
    (services : Services s u p len xs e supplyFn corrected packed)
include h got mode room svc suffix services

theorem decision :
    (∃ post, CancelEntry.run corrected p height s = .ok () post) ↔
      Permitted s p len xs e supplyFn corrected packed := by
  have chosen (i : Ptr) := CancelEntryAccount.chosen (i:=i) h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨i,v,op,_⟩ := (CancelEntryAccount.success h got (by omega) svc mode).mp ok
    obtain ⟨market,page⟩ := services i v op
    exact ⟨i,(chosen (i:=i)).mp ⟨v,op⟩,
      (CancelSealSigned.decision h got mode room svc op suffix market page).mp ⟨post,ok⟩⟩
  · rintro ⟨i,hit,rule⟩
    obtain ⟨v,op⟩ := (chosen (i:=i)).mpr hit
    obtain ⟨market,page⟩ := services i v op
    exact (CancelSealSigned.decision h got mode room svc op suffix market page).mpr rule

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    ∃ i v, Chosen s p xs e i ∧ Selected s u v p xs e i ∧
      Required s p len i xs e (supplyFn i) corrected packed ∧
      Receipt s post p len (base v) i xs e packed (priorKeys s p len i xs e (supplyFn i) corrected packed) := by
  obtain ⟨i,v,op,sel,_⟩ := (CancelEntryAccount.success h got (by omega) svc mode).mp ok
  have chosen := (CancelEntryAccount.chosen h got (by omega) svc
    ⟨suffix.canonical,suffix.original⟩).mp ⟨v,op⟩
  obtain ⟨market,page⟩ := services i v op
  exact ⟨i,v,chosen,sel,CancelSealFull.complete h got mode room svc op suffix market page ok⟩

theorem refused :
    (∃ code v, CancelEntry.run corrected p height s = .err code v ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
    ¬Permitted s p len xs e supplyFn corrected packed := by
  rw [← decision h got mode room svc suffix services]
  refine ⟨?_,BankShape.rollback⟩
  rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
  rw [err] at ok
  contradiction

end Program.CancelChooseSlot
