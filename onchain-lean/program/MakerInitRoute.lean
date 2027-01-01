import MakerInitTerms
import BankCreationCarry
import BankCreateExtra

namespace Program.MakerInitRoute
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

abbrev actor (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 0
abbrev dstB (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev dstP (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 2
abbrev program (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 3
abbrev first (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  MakerInit.newBook (actor p xs) (dstB p xs) (program p xs) (OwnerPair.program p xs len)
    (OwnerPair.message p xs)
abbrev second (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  MakerInit.newPrice (actor p xs) (dstB p xs) (dstP p xs) (program p xs) (OwnerPair.program p xs len)
abbrev finish (p : Ptr) (xs : List SerializedAccSpec) (bb pb : UInt8) :=
  MakerInit.configure (actor p xs) (dstB p xs) (dstP p xs) (OwnerPair.message p xs) bb pb

def Selected (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  40 ≤ len.toNat ∧ (message s p xs len).take 8 = MakerInitRule.selector

variable (h : BankObserved.Input s p xs len)
include h

theorem small (few : xs.length < 4) :
    MakerInit.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 4) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq h.wire]
    exact Nat.not_le.mpr few
  rw [MakerInit.entry,MakerClock.bind (MakerRoute.num h.wire),decide_eq_false no]
  rfl

theorem tag (size : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x67c2135b12fbdaaf ↔
      (message s p xs len).take 8 = MakerInitRule.selector :=
  AccountImage.tagEq (BankLayout.instruction h.wire h.low).2.1
    (by rw [message,BankWire.length];exact size) _

theorem route (many : 4 ≤ xs.length) :
    MakerInit.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x67c2135b12fbdaaf)
      SolanaM.require (len >= 40) Err.invalidInstructionData
      let bb ← first p xs len
      let pb ← second p xs len
      SolanaM.require (len >= 577) Err.invalidInstructionData
      if UInt64.ofNat xs.length == 4 then finish p xs bb pb
      else CreateWire.extra (program p xs) (UInt64.ofNat xs.length-4) 1 2 0 : SolanaM Unit) s := by
  have enough : SolanaM.require (decide (UInt64.ofNat xs.length ≥ 4)) Err.notEnoughAccountKeys s =
      .ok () s := by
    apply (require_ok_iff ..).mpr
    rw [decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq h.wire]
    exact ⟨many,rfl⟩
  rw [MakerInit.entry,MakerClock.bind (MakerRoute.num h.wire),MakerClock.bind enough,
    MakerClock.bind (h.wire.parse4_valid many)]

theorem accepted :
    MakerInit.entry p s = .ok () post ↔
    xs.length = 4 ∧ Selected s p xs len ∧ 577 ≤ len.toNat ∧
    ∃ bb t pb u, first p xs len s = .ok bb t ∧ second p xs len t = .ok pb u ∧
      finish p xs bb pb u = .ok () post := by
  by_cases many : 4 ≤ xs.length
  · rw [route h many]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,Owner.check,loadU64,rawLoadU64,
      UInt64.add_zero,SvmStep.ok.injEq,beq_iff_eq,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
      exists_and_left,exists_eq_left,and_assoc]
    constructor
    · rintro ⟨eight,_,rfl,_,rfl,id,len40,bb,t,one,pb,u,two,width,done⟩
      split at done
      · next count =>
        have eq : xs.length = 4 := (MakerRoute.countEq h.wire).symm.trans
          (congrArg UInt64.toNat count)
        exact ⟨eq,⟨len40,(tag h eight).mp id⟩,width,bb,t,one,pb,u,two,done⟩
      · exact False.elim (BankCreateExtra.scan _ _ _ _ _ _ _ done)
    · rintro ⟨count,⟨len40,id⟩,width,bb,t,one,pb,u,two,done⟩
      have eight : 8 ≤ len.toNat := by omega
      refine ⟨eight,_,rfl,_,rfl,(tag h eight).mpr id,len40,bb,t,one,pb,u,two,width,?_⟩
      rw [ite_eq_left (by rw [count];rfl)]
      exact done
  · rw [small h (by omega)]
    simp [show xs.length ≠ 4 by omega]

end Program.MakerInitRoute
