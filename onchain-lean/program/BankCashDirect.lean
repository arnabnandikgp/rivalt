import BankCashAdmission

namespace Program.BankCashDirect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects

variable (h : Profile s p xs len r keys w) (cnt : xs.length = 9) (wide : 16 ≤ len.toNat)
    (sh : Shape xs (receiver s p xs len)) (direct : CashWitness.Direct (dataRows s p xs).m w)
include h cnt wide sh direct

theorem route :
    CashSigned.entry p s = .ok () post ↔
      ∃ t, inspect (layout p xs len) s = .ok () t ∧
        CashRoute.scalar (layout p xs len) (units s p xs len) w t = .ok () post := by
  have good : SolanaM.require (len >= 16) Err.invalidInstructionData =
      (pure () : SolanaM Unit) := by
    have eq : (16:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr wide
    simp [SolanaM.require,eq];rfl
  have pass (t : SvmState) (pre : inspect (layout p xs len) s = .ok () t) :
      CashWitness.choose (layout p xs len) (units s p xs len) 9 w t = .ok () t := by
    have test := admission h (by omega) sh
    have im := linked h (by omega) sh
    have valid := test.iff.mp ⟨_,pre⟩
    have cap : Wire.read (dataRows s p xs).m.data 150 4 ≤ 16 := valid.2.2.1.2.2.2.2.2.2.2.1
    have view := OwnerRead.margin (after im.m (test.frame t pre)).bytes im.ms cap
    rw [CashWitness.profile view direct]
    rfl
  have last (t : SvmState) (pre : inspect (layout p xs len) s = .ok () t) :
      loadU64 (CashRoute.slots p xs).msg 8 t = .ok (units s p xs len) t := by
    have eq := BankCashScan.amount h.wire wide ((admission h (by omega) sh).frame _ pre)
    exact congrArg (fun a => SvmStep.ok a t) eq
  have skip : CashSigned.remaining (layout p xs len).m (layout p xs len).tok 9 w =
      (pure 0 : SolanaM Ptr) := rfl
  rw [BankCashWire.route h.wire h.selector (by constructor <;> omega),cnt,
    show UInt64.ofNat 9 = 9 by rfl,body,good,skip]
  simp only [BankCashScan.move (layout p xs len),bind_ok_iff,OwnerContext.one,pure_ok_iff,true_and,exists_eq_left]
  constructor
  · rintro ⟨u,pre,z,t,read,_,_,⟨rfl,rfl⟩,v,path,rest⟩
    rw [last u pre] at read
    cases read
    rw [pass _ pre] at path
    cases path
    exact ⟨_,pre,rest⟩
  · rintro ⟨u,pre,rest⟩
    exact ⟨u,pre,_,_,last u pre,0,u,⟨rfl,rfl⟩,_,pass _ pre,rest⟩

end Program.BankCashDirect
