import DefaultRecoveryBank

namespace Program.DefaultRecoveryRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open DefaultRecoveryPlan (admitCase)
open DefaultRecoveryBank (Bank inputs)
open DefaultRecoveryPublish (Written)
open BankWire (message)
open DefaultRecoveryWire (route)
open GovernProof (Success)

variable (h : Bank s p len xs rt (rows b rest)) (sel : selected (message s p xs len))
include h sel

theorem applied (op : route (slots p xs len) (UInt64.ofNat rest.length) s = .ok () t) :
    admitCase rt s.slot (message s p xs len) b rest ∧ Written s t (slots p xs len) b := by
  rw [route,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨w,marker,tail⟩ := op
  have same := DefaultRecoveryBank.unique (q:=slots p xs len) marker
  subst w
  obtain ⟨⟨⟩,y,head,called⟩ := (bind_ok_iff ..).mp tail
  obtain ⟨diff,hd,eq⟩ := (DefaultRecoveryCheck.checked h.input).mp head
  subst y
  have ready := inputs h sel diff hd
  have lay := DefaultRecoverySpace.layout h.input diff
  rw [DefaultRecoveryBody.parts,bind_ok_iff] at called
  obtain ⟨z,v,step,final⟩ := called
  have verified := DefaultRecoveryBody.checked ready
  have good : admitCase rt s.slot (message s p xs len) b rest :=
    ⟨sel,diff,hd,verified.1.mp ⟨z,v,step⟩⟩
  obtain ⟨w,posted,effect⟩ := DefaultRecoveryPublish.posted ready.im lay (verified.2 z v step) good
  rw [posted] at final
  cases final
  exact ⟨good,effect⟩

theorem complete (diff : distinct b) (hd : header rt b) (ok : approved rt s.slot b rest) :
    Success (route (slots p xs len) (UInt64.ofNat rest.length) s) := by
  have marker := DefaultRecoveryBank.passes ((DefaultRecoveryInput.canonical h.input).mpr diff)
  have ready := inputs h sel diff hd
  have lay := DefaultRecoverySpace.layout h.input diff
  have verified := DefaultRecoveryBody.checked ready
  obtain ⟨z,v,step⟩ := verified.1.mpr ok
  have good : admitCase rt s.slot (message s p xs len) b rest := ⟨sel,diff,hd,ok⟩
  obtain ⟨w,posted,_⟩ := DefaultRecoveryPublish.posted ready.im lay (verified.2 z v step) good
  rw [Success,route,bind marker,bind ((DefaultRecoveryCheck.checked h.input).mpr ⟨diff,hd,rfl⟩),
    DefaultRecoveryBody.parts,bind step]
  exact ⟨w,posted⟩

end Program.DefaultRecoveryRoute
