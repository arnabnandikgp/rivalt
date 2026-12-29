import BankSampleLayout

namespace Program.BankSampleAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}
open BankSampleLayout FundSampleRoute BankSampleForm BankObserved
open BankSampleDecision (Rule Result)
variable {out : Raw} {event : Bytes}

structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  address : FundSampleAdmission.Responses s (slots p xs len) e (inputRows s p xs)
  role : ∀ t, FundSampleAdmission.admit (slots p xs len) s = .ok () t →
    FundSampleClock.Answer t (slots p xs len) e (inputRows s p xs)

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (keys : Nat → Key) : Prop extends BankFundRuntime.Base s p xs len e keys where
  room : 1176 ≤ s.stackSp.toNat
  positive : 0 ≤ e.clock.time
  service : Fits xs len → Body xs (receiver s p xs len) → Services s p xs len e

def Configured (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Fits xs len → Body xs (receiver s p xs len) → FundConfig.Valid (row s p xs 6)

variable (h : Runtime s p xs len e keys)
include h

theorem clock : FundSampleClock.Runtime s e := ⟨h.room,h.serialized.low,h.aligned,h.slot,h.now,h.positive⟩

theorem table (fits : Fits xs len) (b : Body xs (receiver s p xs len)) : Table s p xs len :=
  ⟨h.serialized.wire,h.serialized.low,BankSampleForm.distinct fits.1 b⟩

variable (sel : (message s p xs len).take 8 = tag) (fits : Fits xs len)
include sel fits

theorem payload : message s p xs 168 = FundingWire.arguments (message s p xs len) := by
  obtain ⟨size,_,im⟩ := arguments h.serialized sel fits.2
  have same := BankWire.readback _ _ _ im
  rw [size] at same
  exact same

theorem link (b : Body xs (receiver s p xs len)) (cfg : FundConfig.Valid (row s p xs 6)) :
    FundSampleInput.Linked s p xs (slots p xs len) e (inputRows s p xs) (message s p xs 168) len := by
  have tab := table h fits b
  have msg := (BankLayout.instruction tab.wire tab.below).1
  have calls := h.service fits b
  obtain ⟨left,mid⟩ := BankSampleLink.order tab fits.1 b
  have risk := BankFundRuntime.data h.toBase (by have := fits.1;omega) b.risk
  have fund := BankFundRuntime.data h.toBase (by have := fits.1;omega) b.funding
  have acc := BankFundRuntime.data h.toBase (by have := fits.1;omega) b.accumulator
  rw [payload h sel fits]
  obtain ⟨size,head,im⟩ := arguments h.serialized sel fits.2
  exact ⟨tab.wire,fits.1,rfl,head,size,im,msg,cfg,BankSampleRuntime.imagesAt h.toBase fits.1 b,
    clock h,calls.address,calls.role,left,mid,BankTable.next tab risk fund.index,
    BankTable.next tab fund acc.index,BankTable.tail tab acc⟩

end Program.BankSampleAccess
