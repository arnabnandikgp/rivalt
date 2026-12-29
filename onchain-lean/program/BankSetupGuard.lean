import BankSetupWire
import BankSetupReject

namespace Program.BankSetupGuard
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankSetupWire
variable {xs : List SerializedAccSpec} {msg pid n : Ptr}

theorem surplus (sys : Ptr) (funded : Bool) (v w : SvmState) :
    ObserveSetup.extra sys funded v ≠ .ok () w := by
  simp [ObserveSetup.extra,bind_ok_iff,SolanaM.fail]

theorem riskSize (ok : ObserveSetup.risk p n msg len pid s = .ok () t) :
    10 ≤ len ∧ n = 7 := by
  simp only [ObserveSetup.risk,bind_ok_iff] at ok
  obtain ⟨⟨g,b,d,m,st,a,sys,ix,id⟩,v,_,tail⟩ := ok
  simp only [beq_iff_eq,ge_iff_le] at tail
  obtain ⟨_,_,_,_,_,_,last⟩ := tail
  by_cases enough : 10 ≤ len
  · by_cases count : n = 7
    · exact ⟨enough,count⟩
    simp [enough,count,bind_ok_iff,surplus] at last
  simp [enough,bind_ok_iff,require_ok_iff] at last

theorem fundSize (wire : ValidSerializedInput s p xs len) (many : 9 ≤ xs.length)
    (ok : ObserveSetup.funding p n msg len pid s = .ok () t) :
    33 ≤ len ∧ s.readU8 (msg+8) ≤ 1 ∧ 33 + 4*(s.readU32 (msg+29)).toUInt64 ≤ len ∧ n = 9 := by
  unfold ObserveSetup.funding at ok
  rw [SetupDispatch.advance _ (ConstructiveCpiFwd.parse9_valid wire many)] at ok
  dsimp only at ok
  rw [bind_ok_iff] at ok
  obtain ⟨⟨fits,k⟩,u,read,rest⟩ := ok
  simp only [bind_ok_iff,require_ok_iff,beq_iff_eq] at rest
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,⟨yes,_⟩,last⟩ := rest
  have count : n = 9 := by
    by_cases full : n = 9
    · exact full
    rw [ite_eq_right full] at last
    exact (surplus _ _ _ _ last).elim
  subst fits
  by_cases wide : 33 ≤ len
  · simp only [ObserveSetup.terms,ge_iff_le,wide,ite_true,Bind.bind,SolanaM.bind,loadU8,loadU32,
      rawLoadU8,rawLoadU32,Pure.pure,SolanaM.pure,SvmStep.ok.injEq,Prod.mk.injEq,
      Bool.and_eq_true,decide_eq_true_eq] at read
    exact ⟨wide,read.1.1.1,read.1.1.2,count⟩
  simp [ObserveSetup.terms,wide,Pure.pure,SolanaM.pure] at read

theorem missingRisk (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = riskTag) (few : xs.length < 7) :
    ObserveSetup.entry p s = .err Err.notEnoughAccountKeys s := by
  have short : ¬ 7 ≤ UInt64.ofNat xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
    exact Nat.not_le_of_lt few
  rw [BankSetupWire.risk h tag]
  simp only [ObserveSetup.risk,Input.parse7,Input.numAccounts,Bind.bind,SolanaM.bind,
    rawLoadU64,h.wire.numAccsEq,SolanaM.require,ge_iff_le,decide_eq_true_eq,short,ite_false,SolanaM.fail]

theorem missingFunding (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = fundTag) (few : xs.length < 9) :
    ObserveSetup.entry p s = .err Err.notEnoughAccountKeys s := by
  have short : ¬ 9 ≤ UInt64.ofNat xs.length := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
    exact Nat.not_le_of_lt few
  rw [BankSetupWire.funding h tag]
  simp only [ObserveSetup.funding,Input.parse9,Input.numAccounts,Bind.bind,SolanaM.bind,
    rawLoadU64,h.wire.numAccsEq,SolanaM.require,ge_iff_le,decide_eq_true_eq,short,ite_false,SolanaM.fail]

theorem riskPrefix (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = riskTag) (ok : ObserveSetup.entry p s = .ok () t) :
    xs.length = 7 ∧ 10 ≤ len ∧
    Observation.arguments (message s p xs len) =
      ObserveRisk.ix (BankSetupForm.confidence (Observation.arguments (message s p xs len))) := by
  rw [BankSetupWire.risk h tag] at ok
  obtain ⟨wide,count⟩ := riskSize ok
  have size := congrArg UInt64.toNat count
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64] at size
  refine ⟨size,wide,?_⟩
  have enough : 10 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
  have width : (message s p xs len).length = len.toNat := BankWire.length ..
  have cut : Observation.arguments (message s p xs len) = (message s p xs len).take 10 := by
    rw [Observation.arguments,ite_eq_left tag]
  rw [cut]
  apply BankSetupForm.risk (len := 10)
  · rw [List.length_take,Nat.min_eq_left (by omega)]
    rfl
  exact ⟨rfl,by rw [List.take_take];exact tag⟩

theorem fundingPrefix (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = fundTag) (ok : ObserveSetup.entry p s = .ok () t) :
    xs.length = 9 ∧ ∃ n : Ptr, 33 + 4*n ≤ len ∧
      ObserveTerms.Form (Observation.arguments (message s p xs len)) n := by
  have many : 9 ≤ xs.length := by
    by_cases few : xs.length < 9
    · rw [missingFunding h tag few] at ok
      contradiction
    omega
  rw [BankSetupWire.funding h tag] at ok
  obtain ⟨wide,fast,fits,count⟩ := fundSize h.wire many ok
  have size := congrArg UInt64.toNat count
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64] at size
  let n := s.readU32 (OwnerPair.message p xs+29)
  refine ⟨size,n.toUInt64,fits,?_⟩
  have bytes := (BankLayout.instruction h.wire h.low).2.1
  have width : (message s p xs len).length = len.toNat := BankWire.length ..
  have low : 33 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
  have cap := UInt64.le_iff_toNat_le.mp fits
  have bound := n.toNat_lt
  change (33+4*n.toUInt64 : Ptr).toNat ≤ len.toNat at cap
  rw [UInt64.toNat_add,UInt64.toNat_mul,show (4:Ptr).toNat = 4 by rfl,
    show (33:Ptr).toNat = 33 by rfl,UInt32.toNat_toUInt64] at cap
  have room : 33 + 4*n.toNat ≤ (message s p xs len).length := by omega
  have value : read (message s p xs len) 29 4 = n.toNat := (read32 bytes 29 (by omega)).symm
  have cut : Observation.arguments (message s p xs len) =
      (message s p xs len).take (33+4*n.toNat) := by
    simp only [Observation.arguments,tag,value,fundTag]
    rfl
  rw [cut]
  have prefixBytes := BankWirePair.take bytes (33+4*n.toNat)
  have full := List.length_take_of_le room
  have enough : 33 ≤ ((message s p xs len).take (33+4*n.toNat)).length := by omega
  constructor
  · rw [List.take_take,Nat.min_eq_left (by omega)]
    exact tag
  · rw [full,UInt32.toNat_toUInt64]
  · rw [UInt32.toNat_toUInt64]
    exact (read32 prefixBytes 29 enough).symm
  · rw [← BankSetupForm.compressed enough prefixBytes]
    exact UInt8.le_iff_toNat_le.mp fast

theorem riskRefusal (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = riskTag)
    (bad : xs.length ≠ 7 ∨ len < 10) :
    ∃ code v, ObserveSetup.entry p s = .err code v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  obtain ⟨n,wide,_⟩ := riskPrefix h tag ok
  exact bad.elim (fun no => no n) (UInt64.not_lt.mpr wide)

theorem fundRefusal (h : BankObserved.Input s p xs len)
    (tag : (message s p xs len).take 8 = fundTag)
    (bad : xs.length ≠ 9 ∨ ¬ BankSetupForm.Funding (Observation.arguments (message s p xs len))) :
    ∃ code v, ObserveSetup.entry p s = .err code v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  obtain ⟨n,k,_,form⟩ := fundingPrefix h tag ok
  exact bad.elim (fun no => no n) (fun no => no ⟨k,form⟩)

open Governance BankObservationComplete
variable {e : Env} {keys : Nat → Key} {lookup : Derive}
    (runtime : BankObservationRuntime.Runtime s p xs len e keys lookup)
    (sel : BankRefreshSigned.Selector s p xs len)
include runtime sel

theorem refreshReceipt :
    BankObservationReceipt.Receipt s p xs len e keys lookup (ObserveSetup.entry p s) := by
  rw [BankSetupWire.refresh runtime.serialized sel]
  exact BankRefreshSigned.complete runtime sel

theorem refreshRefusal : (¬ Request s p xs len e keys lookup) ↔
    ∃ code scratch, ObserveSetup.entry p s = .err code scratch ∧ traceOf scratch = traceOf s ∧
      OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  rw [BankSetupWire.refresh runtime.serialized sel]
  exact BankRefreshSigned.refused runtime sel

end Program.BankSetupGuard
