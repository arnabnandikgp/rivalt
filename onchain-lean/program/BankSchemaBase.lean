import BankSchema

namespace Program.BankSchemaBase
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

variable (h : GovernRoot.Linked s gov cfg dom pid e g c d) (base : Base e g c d)
include h base

theorem protocol (old : byte c 8 ≠ 7) :
    Govern.authority gov cfg dom pid s = .err 6004 s := by
  have mark : requireNonDup gov Err.invalidAccountData s = .ok () s :=
    (requireNonDup_ok_iff ..).mpr ⟨h.signer,rfl⟩
  have sig : requireSigner gov Err.missingRequiredSignature s = .ok () s :=
    (requireSigner_ok_iff ..).mpr ⟨h.signed.mpr base.signer,rfl⟩
  have bad := BankSchema.bad (width := 42) h.config h.id h.sizeP
    (by rw [h.sizeP];decide) base.config old 6004
  rw [GovernRoot.parts]
  simp only [GovernRoot.start,Bind.bind,SolanaM.bind,mark,sig,bad]

theorem domain (current : byte c 8 = 7) (old : byte d 8 ≠ 7) :
    Error (Govern.authority gov cfg dom pid s) 6004 := by
  have first := (GovernRoot.first h s).mpr
    ⟨⟨base.signer,valid (width := 42) h.config h.sizeP base.config current⟩,rfl⟩
  have lookup := GovernLookup.protocol h.config (by have := h.room;omega) h.protocol
  obtain ⟨v,step⟩ := lookup.iff.mpr base.config.address
  have f := lookup.frame v step
  have same : readPubkey v (AccountView.dataPtr cfg+10) = readPubkey v (AccountView.keyPtr gov) :=
    (GovernInput.linked (after h.config f) (keyAfter h.owner f) 10
      (by rw [h.sizeP];decide)).mpr base.governance
  have key : requireKeyEq (AccountView.dataPtr cfg+10) (AccountView.keyPtr gov)
      Err.invalidAccountData v = .ok () v := (requireKeyEq_ok_iff ..).mpr ⟨same,rfl⟩
  have bad := BankSchema.bad (width := 82) (after h.domainImage f) (keyAfter h.id f) h.sizeD
    (by rw [h.sizeD];decide) base.domain old 6004
  have failed : GovernRoot.next gov cfg dom pid v = .err 6004 v := by
    simp only [GovernRoot.next,Bind.bind,SolanaM.bind,key,bad]
  rw [GovernRoot.parts]
  exact ⟨v,by simp only [Bind.bind,SolanaM.bind,first,step,failed]⟩

theorem accepted (current : byte c 8 = 7) (also : byte d 8 = 7) :
    GovernContract.Root e g c d :=
  ⟨base.signer,BankSchema.record (width := 42) h.config h.sizeP base.config current,
    base.governance,BankSchema.record (width := 82) h.domainImage h.sizeD base.domain also⟩

theorem denied (no : ¬ GovernContract.Root e g c d) :
    Error (Govern.authority gov cfg dom pid s) 6004 := by
  by_cases ok : byte c 8 = 7
  · exact domain h base ok (fun yes => no (accepted h base ok yes))
  exact ⟨s,protocol h base ok⟩

end Program.BankSchemaBase
