import AdlPermitRoute

namespace Program.AdlPermitSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitBank (Bank)
open AdlPermitStored (Written)
open BankWire (message)
open GovernProof (Success)
variable {all out : List Row} {ev : Bytes}

theorem shape (ok : attempt rt slot msg all = some (out,ev)) :
    ∃ b rest k, all = rows b rest ∧ admitCase rt slot msg b rest k ∧
      out = rows (output rt msg b k) rest ∧ ev = event msg b := by
  match all with
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_] =>
    simp [attempt] at ok
  | g0::d0::m0::st0::role0::risk0::e0::ma0::ip0::l0::r0::dst0::sys0::tail =>
    let b : Bundle := ⟨g0,d0,m0,st0,role0,risk0,e0,ma0,ip0,l0,r0,dst0,sys0⟩
    obtain ⟨k,h,eq,last⟩ := (AdlPermitPlan.attempted (b:=b) (rest:=tail)).mp ok
    exact ⟨b,tail,k,rfl,h,eq,last⟩

theorem full (enough : 13 ≤ all.length) : ∃ b rest, all = rows b rest := by
  match all with
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_] =>
    simp at enough
  | g0::d0::m0::st0::role0::risk0::e0::ma0::ip0::l0::r0::dst0::sys0::tail =>
    exact ⟨⟨g0,d0,m0,st0,role0,risk0,e0,ma0,ip0,l0,r0,dst0,sys0⟩,tail,rfl⟩

variable (h : Bank s p len xs rt all)
include h

theorem applied (op : AdlPermit.entry p s = .ok () t) :
    ∃ b rest k, all = rows b rest ∧ admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k := by
  rw [AdlPermitWire.decode h.input.bank] at op
  split at op
  · rename_i sel
    split at op
    · rename_i enough
      split at op
      · rename_i size
        have selected : selected (message s p xs len) :=
          ⟨by rw [BankWire.message,BankWire.length];exact UInt64.le_iff_toNat_le.mp size,sel⟩
        obtain ⟨b,rest,rfl⟩ := full (show 13 ≤ all.length by rw [h.input.count];exact enough)
        rw [AdlPermitWire.parsed h.input.bank enough,AdlPermitBank.count h.input] at op
        obtain ⟨k,good,out⟩ := AdlPermitRoute.applied h selected op
        exact ⟨b,rest,k,rfl,good,out⟩
      · contradiction
    · contradiction
  · contradiction

theorem complete : Success (AdlPermit.entry p s) ↔
    ∃ out, attempt rt s.slot (message s p xs len) all = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨b,rest,k,rfl,good,_⟩ := applied h op
    exact ⟨_,AdlPermitPlan.attempted.mpr ⟨k,good,rfl,rfl⟩⟩
  · rintro ⟨⟨output,ev⟩,op⟩
    obtain ⟨b,rest,k,rfl,good,_,_⟩ := shape op
    obtain ⟨sel,diff,hd,req,ok⟩ := good
    have enough := AdlPermitInput.many h.input
    have size := sel.1
    rw [BankWire.message,BankWire.length] at size
    rw [AdlPermitWire.decode h.input.bank,ite_eq_left sel.2,ite_eq_left enough,
      ite_eq_left (show (16:Ptr) ≤ len from UInt64.le_iff_toNat_le.mpr size),AdlPermitWire.parsed h.input.bank enough,
      AdlPermitBank.count h.input]
    exact AdlPermitRoute.complete h sel diff hd req ok

theorem refused : attempt rt s.slot (message s p xs len) all = none ↔
    ∃ code st, AdlPermit.entry p s = .err code st ∧
      OwnerReceipt.visible s (AdlPermit.entry p s) = s := by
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

end Program.AdlPermitSigned
