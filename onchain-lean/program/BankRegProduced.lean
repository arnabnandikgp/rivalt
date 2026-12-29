import BankRegAllocation

namespace Program.BankRegProduced
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankSetupLedger BankSingleRent
open BankAuthority CreateBank
variable {xs : List SerializedAccSpec} {op : Op} {e : Env} {hash : Registry.Digest}
open BankRegAllocation

theorem marginSize {m : Raw} {mode : UInt8} (h : Registry.user e m mode = true) :
    m.data.length = 1698 := by
  simp only [Registry.user,Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at h
  exact h.1.1.1.1.1.1.2

theorem layoutSize {a : Raw} (h : Registry.layoutOK e a = true) : a.data.length = 64 := by
  simp only [Registry.layoutOK,Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at h
  exact h.1.1.1.2

theorem created (link : Linked s p xs len op e hash) (rule : Rule s p xs len op e hash) :
    Produced s p xs len op e hash := by
  cases op
  case root =>
    obtain ⟨_,out,call⟩ := rule
    obtain ⟨ready,_,_,b,_,rfl⟩ := (RegisterRoot.host ..).mp call
    refine ⟨ready,[_],_,[],call,.cons rfl rfl .nil,rfl,rfl,?_⟩
    simp [RegisterRoot.initialized,RegisterRoot.record,RegisterRoot.payload,field,
      link.layout.size,Creation.zeros,Wire.width,space]
  case child =>
    obtain ⟨_,par,out,call⟩ := rule
    obtain ⟨ready,_,_,rfl,b,_,rfl⟩ :=
      (RegisterChild.host _ _ _ _ _ _ _ _ _ _ link.directory.size).mp call
    refine ⟨ready,[_],_,[],call,.cons rfl rfl .nil,rfl,rfl,?_⟩
    simp [RegisterChild.initialized,RegisterChild.record,RegisterChild.payload,field,
      link.directory.size,Creation.zeros,Wire.width,space]
  case page =>
    obtain ⟨_,par,out,ev,call⟩ := rule
    obtain ⟨ready,_,_,rfl,rfl,b,_,rfl⟩ := (RegisterPage.host ..).mp call
    refine ⟨ready,[_],_,[_],call,.cons rfl rfl .nil,rfl,rfl,?_⟩
    exact RegisterPage.size link.directory.size _ b
  case cross =>
    obtain ⟨_,out,call⟩ := rule
    obtain ⟨ready,ok,b,_,rfl⟩ := (RegisterCross.host ..).mp call
    refine ⟨ready,[_],_,[],call,.cons rfl rfl .nil,rfl,rfl,?_⟩
    simp [RegisterCross.initialized,RegisterCross.data,RegisterExec.record,RegisterExec.prefixBytes,
      field,marginSize ok.1,Creation.zeros,asBytes,Wire.width,space]
  case residual =>
    obtain ⟨_,out,call⟩ := rule
    obtain ⟨ready,_,ok,b,_,rfl⟩ := (RegisterResidual.host ..).mp call
    refine ⟨ready,[_,_],_,[],call,.cons rfl rfl (.cons rfl rfl .nil),rfl,rfl,?_⟩
    simp [RegisterResidual.initialized,RegisterResidual.record,field,marginSize ok.1,
      Creation.zeros,asBytes,Wire.width,space]
  case position =>
    obtain ⟨_,out,call⟩ := rule
    obtain ⟨ready,ok,_,b,_,rfl⟩ := (RegisterPosition.host _ _ _ _ _ _ _ _ _ link.2).mp call
    refine ⟨ready,[_,_,_],_,[],call,.cons rfl rfl (.cons rfl rfl (.cons rfl rfl .nil)),rfl,rfl,?_⟩
    simp [RegisterPosition.initialized,RegisterPosition.data,RegisterExec.record,RegisterExec.prefixBytes,
      field,layoutSize ok.1,Creation.zeros,asBytes,Wire.width,space]

end Program.BankRegProduced
