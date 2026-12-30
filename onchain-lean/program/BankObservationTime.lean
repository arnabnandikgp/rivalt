import BankObservationPrice

namespace Program.BankObservationTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}
open BankObservationPrice

def publication (c : RiskWire.Clock) (a f : Raw) : Option Ptr :=
  let k := read f.data 86 8
  let time := RiskWire.signed f.data 94 8
  if k ≤ c.slot ∧ c.slot ≤ k+4000 ∧ 0 ≤ time ∧ time ≤ c.time ∧ c.time ≤ time+600 ∧
      read a.data 119 8 ≤ k ∧ RiskWire.signed a.data 127 8 ≤ time then none else some 6018

def sequence (st a f : Raw) : Option Ptr :=
  if word a 111 = 0 then none
  else if key a 79 = f.account.key then
    if word a 111 < word f 46 then none else some 6018
  else if word a 169 < word st 42 then none else some 6018

variable (h : ObserveApprove.Inputs s mp sp ap feed clock m st a f c)
include h

theorem time : ObserveApprove.window ap (AccountView.dataPtr feed) clock s =
    response s (publication c a f) := by
  let fp := AccountView.dataPtr feed
  have fs := h.fs
  have sz := h.sz
  have pub : (s.readU64 (fp+86)).toNat = read f.data 86 8 := read64 h.oracle 86 (by omega)
  have old : (s.readU64 (ap+119)).toNat = read a.data 119 8 := read64 h.snap 119 (by omega)
  have ts : (s.readU64 (fp+94)).toBitVec.toInt = RiskWire.signed f.data 94 8 :=
    OwnerDelegate.signedRead (read64 h.oracle 94 (by omega))
  have prev : (s.readU64 (ap+127)).toBitVec.toInt = RiskWire.signed a.data 127 8 :=
    OwnerDelegate.signedRead (read64 h.snap 127 (by omega))
  unfold fp at pub ts
  simp only [ObserveApprove.window,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero,
    SolanaM.require,ObserveProof.publication,h.slot,h.now,pub,ts,old,prev,publication]
  split <;> rfl

theorem source : ObserveApprove.source sp ap feed (s.readU64 (AccountView.dataPtr feed+46)) s =
    response s (sequence st a f) := by
  have fs := h.fs
  have sz := h.sz
  have ss := h.ss
  have old : s.readU64 (ap+111) = word a 111 := OwnerRead.wordAt h.snap 111 (by omega)
  have next : s.readU64 (AccountView.dataPtr feed+46) = word f 46 := OwnerRead.wordAt h.oracle 46 (by omega)
  have orig : s.readU64 (ap+169) = word a 169 := OwnerRead.wordAt h.snap 169 (by omega)
  have curr : s.readU64 (sp+42) = word st 42 := OwnerRead.wordAt h.state 42 (by omega)
  have addr : pubkeyEq (ap+79) (AccountView.keyPtr feed) s =
      .ok (key a 79 == f.account.key) s := by
    apply (pubkeyEq_ok_iff ..).mpr
    refine ⟨?_,rfl⟩
    apply Bool.eq_iff_iff.mpr
    rw [beq_iff_eq,decide_eq_true_eq]
    exact (AccountImage.keyEq (AccountImage.asKey h.snap 79 (by omega)) h.key).symm
  by_cases z : word a 111 = 0
  · simp only [ObserveApprove.source,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,old,
      sequence,beq_iff_eq,z,ite_true];rfl
  · by_cases same : key a 79 = f.account.key <;>
      simp only [ObserveApprove.source,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,old,next,addr,orig,curr,
        sequence,beq_iff_eq,same,z,ite_true,ite_false,SolanaM.require,decide_eq_true_eq] <;>
      split <;> rfl

end Program.BankObservationTime
