import BankActivationResult

namespace Program.BankActivationCodes
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open ActivateRoute BankActivationResult

/-! Covers the complete financial error order after account admission,
including failed transitions with provisional writes. -/
theorem executeStep {i : Ptr} {ix : Bytes} (hv : ValidSerializedInput s i xs len) (wide : 16 ≤ len)
    (size : xs.length = 14) (im : BytesAt s (OwnerPair.message i xs) ix) (sz : 16 ≤ ix.length)
    (head : ix.take 8 = tag) (clean : Unique s (slots i xs len)) :
    Activate.entry i s = execute (slots i xs len) s := by
  have eq : accPtr i xs 14 = afterAccsPtr i xs := by rw [afterAccsPtr,size]
  have valid : s.readU64 (afterAccsPtr i xs+8) = 0x1882e47b7b8cc2aa :=
    (AccountImage.tagEq im (by omega) _).mpr head
  have op : Owner.check true s = .ok () s := rfl
  have tail : tailRun (slots i xs len) (UInt64.ofNat xs.length) (accPtr i xs 14) s =
      execute (slots i xs len) s := by
    simp only [tailRun,size,eq,show ¬ UInt64.ofNat 14 > 14 by decide,ite_false,
      Bind.bind,SolanaM.bind,Input.instructionDataAt,Input.programIdAt,rawLoadU64,
      Pure.pure,SolanaM.pure,hv.ixLenEq,decide_eq_true wide,beq_self_eq_true,op,loadU64,UInt64.add_zero,valid]
    rfl
  have markersOk := (unique _ s s).mpr ⟨clean,rfl⟩
  rw [walked hv (by omega)]
  simp only [Bind.bind,SolanaM.bind,markersOk,tail]

theorem admitted {x : ActivateAdmission.Slots} {r : ActivateAdmission.Rows} {ix : Bytes}
    (link : ActivateInput.Linked s p xs len x e r ix) (valid : ActivateAdmission.Allowed e r) :
    outcome (Activate.entry p s) = error e.clock r.st r.a (ActivateInput.rev ix) := by
  have unique := link.keys.mpr (((Activation.counterSet ..).mp valid.2.2).1)
  have gate := ActivateAdmission.checked (link.admission unique)
  obtain ⟨t,ok⟩ := gate.iff.mpr valid
  obtain ⟨h,amount⟩ := ActivateInput.inputs link (gate.frame t ok)
  have clean : Unique s (slots p xs len) := by rw [link.eq];exact unique
  rw [executeStep link.serialized link.wide link.size link.bytes link.len link.head clean,link.eq]
  simp only [execute,Bind.bind,SolanaM.bind,ok,loadU64,rawLoadU64,amount]
  exact transition h _

variable (wide : 16 ≤ len) (runtime : BankActiveComplete.Runtime s p xs len e keys) (size : xs.length = 14)
    (head : (message s p xs len).take 8 = tag) (distinct : BankAlias.Distinct keys xs.length)
    (valid : BankActiveRule.Admission e (rows s p xs))
include wide runtime size head distinct valid

theorem classification :
    outcome (Activate.entry p s) = error e.clock (rows s p xs).st (rows s p xs).a
      (ActivateInput.rev (message s p xs len)) := by
  have orig := (BankAlias.distinct runtime.canonical).mpr distinct
  have auth := BankActiveRule.admission.mpr valid
  have body : BankActiveRequired.Body xs (BankObserved.receiver s p xs len) :=
    ⟨BankActiveBody.admin runtime.id orig size auth.1,
      BankActiveBody.reserves runtime.id orig size auth.2.1,
      fun _ => BankActiveBody.shards runtime.id orig size auth.2.2⟩
  have bank := BankActiveComplete.accounts runtime wide size head body
  exact admitted (BankActiveBank.linked bank (runtime.service wide size head body)) auth

theorem refused (code : UInt64)
    (err : error e.clock (rows s p xs).st (rows s p xs).a
      (ActivateInput.rev (message s p xs len)) = some code) :
    ∃ scratch, Activate.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (Activate.entry p s) = s := by
  have eq := (classification wide runtime size head distinct valid).trans err
  cases step : Activate.entry p s with
  | ok => rw [step] at eq;cases eq
  | err n t =>
    rw [step] at eq
    have same : n = code := Option.some.inj eq
    subst n
    exact ⟨t,rfl,(BankActiveTrace.refused runtime.serialized.wire step).1,rfl⟩

end Program.BankActivationCodes
