import BankFinalLayout

namespace Program.BankFinalAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}
open BankFinalLayout FundFinalRoute BankFinalBody BankObserved BankFinalize
variable {out : FundingWire.Final}

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env)
    (keys : Nat → Key) : Prop extends BankFundRuntime.Base s p xs len e keys where
  room : 808 ≤ s.stackSp.toNat
  service : Fits xs len → Body xs (receiver s p xs len) →
    FundFinalAdmission.Responses s (slots p xs len) e (rows s p xs)

def Configured (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Fits xs len → Body xs (receiver s p xs len) → FundConfig.Valid (row s p xs 3)

variable (h : Runtime s p xs len e keys) (sel : (message s p xs len).take 8 = tag)
    (fits : Fits xs len)
include h sel fits

theorem payload : message s p xs 16 = FundingWire.arguments (message s p xs len) := by
  obtain ⟨size,_,im⟩ := arguments h.serialized sel fits.2
  have same := BankWire.readback _ _ _ im
  rw [size] at same
  exact same

theorem input (b : Body xs (receiver s p xs len)) : BankFinalize.Input s p xs e len := by
  have n := fits.1
  exact ⟨⟨h.serialized.wire,h.serialized.low,BankFinalBody.distinct n b⟩,n,h.id,sel,
    BankFundRuntime.data h.toBase (by omega) b.domain,BankFundRuntime.data h.toBase (by omega) b.market,
    BankFundRuntime.data h.toBase (by omega) b.risk,BankFundRuntime.data h.toBase (by omega) b.funding,
    BankFundRuntime.data h.toBase (by omega) b.accumulator,h.room,h.aligned,h.slot,h.now,h.service fits b⟩

theorem link (b : Body xs (receiver s p xs len)) (cfg : FundConfig.Valid (row s p xs 3)) :
    FundFinalInput.Linked s p xs (slots p xs len) e (rows s p xs) (message s p xs 16) len := by
  have body := input h sel fits b
  have tab := body.table
  have msg := (BankLayout.instruction tab.wire tab.below).1
  rw [payload h sel fits]
  obtain ⟨size,head,im⟩ := arguments h.serialized sel fits.2
  exact ⟨tab.wire,fits.1,rfl,head,size,im,msg,cfg,images body,
    body.address,body.room,tab.below,body.aligned,body.slot,body.now,
    BankTable.next tab body.risk body.funding.index,BankTable.next tab body.funding body.accumulator.index⟩

theorem quiet (cfg : Configured s p xs len) :
    BankFundAttempt.Quiet s (execute (slots p xs len)) := by
  unfold execute
  apply BankFundAttempt.thenQuiet (BankFundTrace.admission _)
  rintro ⟨⟩ t ok
  have b := required h.serialized (by have := h.room;omega) fits.1 ok
  have l := link h sel fits b (cfg fits b)
  have check := FundFinalInput.admission l
  have im := FundFinalInput.inputs l (check.iff.mp ⟨_,ok⟩) (check.frame t ok)
  apply BankFinalStage.wordThen (p := (slots p xs len).msg) (i := 8)
  exact BankFinalFinish.quiet im _

end Program.BankFinalAccess
