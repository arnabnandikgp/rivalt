import DefaultRecoveryHeader

namespace Program.DefaultRecoveryPlan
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
open AdlPermitRule (address mid)
variable {out : List Row} {ev : Bytes}

abbrev admitCase (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle) (rest : List Row) :=
  selected msg ∧ distinct b ∧ header rt b ∧ approved rt slot b rest

theorem attempted : attempt rt slot msg (rows b rest) = some (out,ev) ↔
    admitCase rt slot msg b rest ∧ out = rows (output b) rest ∧ ev = event b := by
  simp only [attempt,rows,Bind.bind,Option.bind_eq_some_iff,guard]
  constructor
  · rintro ⟨_,initial,effect⟩
    split at initial
    · rename_i base
      cases effect
      exact ⟨base,rfl,rfl⟩
    · contradiction
  · rintro ⟨ok,rfl,rfl⟩
    exact ⟨(),ite_eq_left ok,rfl⟩

theorem size (h : admitCase rt slot msg b rest) :
    (event b).length = 181 ∧ (updated b.risk.raw).length = b.risk.raw.data.length := by
  have w := DefaultRecoveryHeader.width h.2.2.1
  have m : 83 ≤ b.m.raw.data.length := w.m
  have risk : 243 ≤ b.risk.raw.data.length := w.risk
  simp only [event,amount,sequence,revision,updated,address,mid,common,field,asBytes,
    List.length_append,Wire.width,List.length_drop,List.length_take,List.length_cons,List.length_nil]
  omega

end Program.DefaultRecoveryPlan
