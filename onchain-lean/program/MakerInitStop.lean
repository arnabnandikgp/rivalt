import MakerInitRead
import BankCreateStopCode

namespace Program.MakerInitStop
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
variable {code : Ptr}

def run (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : SolanaM Unit := do
  let bb ← first p xs len
  let pb ← second p xs len
  SolanaM.require (len >= 577) Err.invalidInstructionData
  if UInt64.ofNat xs.length == 4 then finish p xs bb pb
  else CreateWire.extra (program p xs) (UInt64.ofNat xs.length-4) 1 2 0

def Late (u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (bb pb : UInt8) (code : Ptr) (post : SvmState) :=
  (len.toNat < 577 ∧ code = Err.invalidInstructionData ∧ post = u) ∨
  (577 ≤ len.toNat ∧ ((4 < xs.length ∧ (code = 2040 ∨ code = 6000) ∧ post = u) ∨
    (xs.length = 4 ∧ finish p xs bb pb u = .err code post)))

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) (post : SvmState) :=
  (xs.length < 4 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (4 ≤ xs.length ∧
    ((¬Selected s p xs len ∧ (code = Err.invalidInstructionData ∨ code = Err.invalidAccountData) ∧ post = s) ∨
      (Selected s p xs len ∧ (first p xs len s = .err code post ∨
        ∃ bb t, first p xs len s = .ok bb t ∧ (second p xs len t = .err code post ∨
          ∃ pb u, second p xs len t = .ok pb u ∧ Late u p xs len bb pb code post)))))

variable (wire : BankObserved.Input s p xs len) (many : 4 ≤ xs.length)
include wire many

theorem dispatch (sel : Selected s p xs len) : MakerInit.entry p s = run p xs len s := by
  have forty : len ≥ 40 := UInt64.le_iff_toNat_le.mpr sel.1
  have eight : len ≥ 8 := UInt64.le_iff_toNat_le.mpr (Nat.le_trans (by decide : 8 ≤ 40) sel.1)
  have tag := (MakerInitRoute.tag wire (UInt64.le_iff_toNat_le.mp eight)).mpr sel.2
  rw [MakerInitRoute.route wire many]
  simp only [Bind.bind,SolanaM.bind,decide_eq_true eight,decide_eq_true forty,SolanaM.require,
    ite_true,SolanaM.pure,loadU64,rawLoadU64,UInt64.add_zero,tag,Owner.check,beq_self_eq_true]
  rfl

theorem invalid (bad : ¬Selected s p xs len) :
    MakerInit.entry p s = .err Err.invalidInstructionData s ∨
    MakerInit.entry p s = .err Err.invalidAccountData s := by
  rw [MakerInitRoute.route wire many]
  by_cases eight : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp eight
    by_cases valid : s.readU64 (OwnerPair.message p xs) = 0x67c2135b12fbdaaf
    · have short : ¬len ≥ 40 := fun yes =>
        bad ⟨UInt64.le_iff_toNat_le.mp yes,(MakerInitRoute.tag wire fit).mp valid⟩
      left
      simp only [Bind.bind,SolanaM.bind,decide_eq_true eight,decide_eq_false short,SolanaM.require,
        ite_true,SolanaM.pure,loadU64,rawLoadU64,UInt64.add_zero,valid,Owner.check]
      rfl
    · right
      simp only [Bind.bind,SolanaM.bind,decide_eq_true eight,SolanaM.require,ite_true,SolanaM.pure,
        loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr valid,Owner.check]
      rfl
  rw [decide_eq_false eight]
  exact .inl rfl

theorem stopped (err : run p xs len s = .err code post)
    (a : first p xs len s = .ok bb t) (b : second p xs len t = .ok pb u) :
    Late u p xs len bb pb code post := by
  rw [run,MakerClock.bind a,MakerClock.bind b] at err
  by_cases full : len ≥ 577
  · have width : 577 ≤ len.toNat := UInt64.le_iff_toNat_le.mp full
    refine .inr ⟨width,?_⟩
    rw [decide_eq_true full,MakerClock.bind (show SolanaM.require true Err.invalidInstructionData u =
      .ok () u from rfl)] at err
    by_cases four : xs.length = 4
    · rw [ite_eq_left (by rw [four];rfl)] at err
      exact .inr ⟨four,err⟩
    have no : UInt64.ofNat xs.length ≠ 4 := fun eq =>
      four ((MakerRoute.countEq wire.wire).symm.trans (congrArg UInt64.toNat eq))
    rw [ite_eq_right (by exact fun eq => no (beq_iff_eq.mp eq))] at err
    rcases BankCreateStopCode.scan (program p xs) (UInt64.ofNat xs.length-4) 1 2 0 u with e|e
    · rw [e] at err;cases err;exact .inl ⟨by omega,.inl rfl,rfl⟩
    · rw [e] at err;cases err;exact .inl ⟨by omega,.inr rfl,rfl⟩
  · rw [decide_eq_false full] at err
    change SvmStep.err (α := Unit) Err.invalidInstructionData u = _ at err
    cases err
    exact .inl ⟨Nat.lt_of_not_ge (fun h => full (UInt64.le_iff_toNat_le.mpr h)),rfl,rfl⟩

omit many in
theorem failed (err : MakerInit.entry p s = .err code post) : Failure s p xs len code post := by
  by_cases four : 4 ≤ xs.length
  · refine .inr ⟨four,?_⟩
    by_cases sel : Selected s p xs len
    · refine .inr ⟨sel,?_⟩
      rw [dispatch wire four sel] at err
      cases a : first p xs len s with
      | err c v =>
        simp only [run,Bind.bind,SolanaM.bind,a] at err
        cases err
        exact .inl rfl
      | ok bb t =>
        refine .inr ⟨bb,t,rfl,?_⟩
        cases b : second p xs len t with
        | err c v =>
          simp only [run,Bind.bind,SolanaM.bind,a,b] at err
          cases err
          exact .inl rfl
        | ok pb u => exact .inr ⟨pb,u,rfl,stopped wire four err a b⟩
    · rcases invalid wire four sel with e|e
      · rw [e] at err;cases err;exact .inl ⟨sel,.inl rfl,rfl⟩
      · rw [e] at err;cases err;exact .inl ⟨sel,.inr rfl,rfl⟩
  · rw [MakerInitRoute.small wire (by omega)] at err
    cases err
    exact .inl ⟨by omega,rfl,rfl⟩

end Program.MakerInitStop
