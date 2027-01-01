import DefaultRecoveryRoute

namespace Program.DefaultRecoverySigned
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
open AdlPermitFields (Data Width)
open DefaultRecoveryPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open DefaultRecoveryBank (Bank)
open DefaultRecoveryPublish (Written)
open BankWire (message)
open GovernProof (Success)
variable {all out : List Row} {ev : Bytes}

theorem shape (ok : attempt rt slot msg all = some (out,ev)) :
    ∃ b rest, all = rows b rest ∧ admitCase rt slot msg b rest ∧
      out = rows (output b) rest ∧ ev = event b := by
  match all with
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] =>
    simp [attempt] at ok
  | g0::d0::m0::st0::role0::risk0::e0::ma0::ip0::l0::r0::tail =>
    let b : Bundle := ⟨g0,d0,m0,st0,role0,risk0,e0,ma0,ip0,l0,r0⟩
    obtain ⟨h,eq,last⟩ := (DefaultRecoveryPlan.attempted (b:=b) (rest:=tail)).mp ok
    exact ⟨b,tail,rfl,h,eq,last⟩

theorem full (enough : 11 ≤ all.length) : ∃ b rest, all = rows b rest := by
  match all with
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] =>
    simp at enough
  | g0::d0::m0::st0::role0::risk0::e0::ma0::ip0::l0::r0::tail =>
    exact ⟨⟨g0,d0,m0,st0,role0,risk0,e0,ma0,ip0,l0,r0⟩,tail,rfl⟩

variable (h : Bank s p len xs rt all)
include h

theorem applied (op : DefaultRecovery.entry p s = .ok () t) :
    ∃ b rest, all = rows b rest ∧ admitCase rt s.slot (message s p xs len) b rest ∧
      Written s t (slots p xs len) b := by
  rw [DefaultRecoveryWire.decode h.input.bank] at op
  split at op
  · rename_i sel
    split at op
    · rename_i enough
      have selected : selected (message s p xs len) := by
        have n := congrArg List.length sel
        rw [List.length_take,show DefaultRecoveryWire.tag.length = 8 by rfl] at n
        exact ⟨by omega,sel⟩
      obtain ⟨b,rest,rfl⟩ := full (show 11 ≤ all.length by rw [h.input.count];exact enough)
      rw [DefaultRecoveryWire.parsed h.input.bank enough,DefaultRecoveryBank.count h.input] at op
      obtain ⟨good,out⟩ := DefaultRecoveryRoute.applied h selected op
      exact ⟨b,rest,rfl,good,out⟩
    · contradiction
  · contradiction

theorem complete : Success (DefaultRecovery.entry p s) ↔
    ∃ out, attempt rt s.slot (message s p xs len) all = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨b,rest,rfl,good,_⟩ := applied h op
    exact ⟨_,DefaultRecoveryPlan.attempted.mpr ⟨good,rfl,rfl⟩⟩
  · rintro ⟨⟨output,ev⟩,op⟩
    obtain ⟨b,rest,rfl,good,_,_⟩ := shape op
    obtain ⟨sel,diff,hd,ok⟩ := good
    have enough := DefaultRecoveryInput.many h.input
    rw [DefaultRecoveryWire.decode h.input.bank,ite_eq_left sel.2,ite_eq_left enough,
      DefaultRecoveryWire.parsed h.input.bank enough,
      DefaultRecoveryBank.count h.input]
    exact DefaultRecoveryRoute.complete h sel diff hd ok

theorem refused : attempt rt s.slot (message s p xs len) all = none ↔
    ∃ code st, DefaultRecovery.entry p s = .err code st ∧
      OwnerReceipt.visible s (DefaultRecovery.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,hit⟩ := (complete h).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt s.slot (message s p xs len) all with
    | none => rfl
    | some out =>
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,step⟩
      rw [err] at hit;contradiction

end Program.DefaultRecoverySigned
