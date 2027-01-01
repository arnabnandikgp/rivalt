import DefaultPendingBank

namespace Program.DefaultPendingRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open DefaultPendingBank (Bank system inputs)
open DefaultPendingStored (Written)
open BankWire (message)
open DefaultPendingWire (route allocate body)
open GovernProof (Success)

variable (h : Bank s p len xs rt (rows b rest)) (sel : selected (message s p xs len))
include h sel

theorem applied (op : route (slots p xs len) (UInt64.ofNat rest.length) s = .ok () t) :
    ∃ k, admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k := by
  rw [route,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨y,head,tail⟩ := op
  obtain ⟨diff,hd,eq⟩ := (DefaultPendingCheck.checked h.input).mp head
  subst y
  have service := h.service b rest rfl sel diff hd
  have im := DefaultPendingInput.images h.input ((DefaultPendingInput.canonical h.input).mpr diff)
  have lay := DefaultPendingSpace.layout h.input diff
  have svc := system service im lay (Nat.le_trans (by decide) h.input.bank.room)
  obtain ⟨k,u,issue,called⟩ := (bind_ok_iff ..).mp tail
  obtain ⟨req,stage⟩ := DefaultPendingAllocation.applied im hd svc issue
  obtain ⟨ready,write⟩ := inputs h.input diff sel hd stage (service.after k u issue)
  rw [DefaultPendingBody.parts,bind_ok_iff] at called
  obtain ⟨z,v,step,final⟩ := called
  have verified := DefaultPendingBody.checked ready
  have good : admitCase rt s.slot (message s p xs len) b rest k :=
    ⟨sel,diff,hd,req,verified.1.mp ⟨z,v,step⟩⟩
  obtain ⟨clk,proof⟩ := verified.2 z v step
  obtain ⟨w,posted,effect⟩ := DefaultPendingPublish.posted write proof good
  rw [clk,posted] at final
  cases final
  exact ⟨k,good,DefaultPendingStored.written im lay svc hd issue effect⟩

theorem complete (diff : distinct b) (hd : header rt b)
    (req : proposed rt (message s p xs len) b k) (ok : approved rt s.slot (message s p xs len) b rest) :
    Success (route (slots p xs len) (UInt64.ofNat rest.length) s) := by
  have service := h.service b rest rfl sel diff hd
  have im := DefaultPendingInput.images h.input ((DefaultPendingInput.canonical h.input).mpr diff)
  have lay := DefaultPendingSpace.layout h.input diff
  have svc := system service im lay (Nat.le_trans (by decide) h.input.bank.room)
  obtain ⟨u,issue⟩ := DefaultPendingAllocation.possible im hd svc req
  have stage := (DefaultPendingAllocation.applied im hd svc issue).2
  obtain ⟨ready,write⟩ := inputs h.input diff sel hd stage (service.after k u issue)
  have verified := DefaultPendingBody.checked ready
  obtain ⟨z,v,step⟩ := verified.1.mpr ok
  obtain ⟨clk,proof⟩ := verified.2 z v step
  have good : admitCase rt s.slot (message s p xs len) b rest k := ⟨sel,diff,hd,req,ok⟩
  obtain ⟨w,posted,_⟩ := DefaultPendingPublish.posted write proof good
  rw [Success,route,bind ((DefaultPendingCheck.checked h.input).mpr ⟨diff,hd,rfl⟩),bind issue,
    DefaultPendingBody.parts,bind step,clk]
  exact ⟨w,posted⟩

end Program.DefaultPendingRoute
