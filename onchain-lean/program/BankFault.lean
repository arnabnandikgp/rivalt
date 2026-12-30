import BankPolicy

namespace Program.BankFault
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! On initialized accounts the earliest failed rule determines the
custom code. The attempted trace and rolled-back bank are separate. -/
open BankPolicy OwnerEvents OwnerErrors OwnerFault
open scoped Classical

def Report (s : SvmState) (step : SvmStep Unit) (expected : Option Fault) : Prop :=
  observed step = traceOf s ∧ reason step = expected ∧
  (expected ≠ none → OwnerReceipt.visible s step = s ∧ ¬ GovernProof.Success step)

theorem report {ix : Bytes} {step : SvmStep Unit} {expected : Option Fault}
    (full : OwnerRetire.Matches s p [a,d] r now o m ix step)
    (order : OwnerFault.first (checks r now ix [o,m]) = expected) : Report s step expected := by
  have eq := full.2.1.trans order
  refine ⟨full.1,eq,?_⟩
  cases step with
  | ok => exact fun bad => False.elim (bad eq.symm)
  | err => exact fun _ => ⟨rfl,by simp [GovernProof.Success]⟩

theorem available : (Transfer.next (word m 101)).isSome = true ↔ room m := by
  rw [room]
  simp only [Transfer.next,UInt64.lt_iff_toNat_lt,
    show Custody.largest.toNat = 18446744073709551615 by rfl]
  split <;> simp <;> omega

theorem clear : OwnerRetire.allowed m = true ↔ empty m := by
  simp only [OwnerRetire.allowed,Bool.and_eq_true,beq_iff_eq,OwnerContract.clear_iff,
    OwnerFrame.everySlot,empty]
  exact ⟨fun ⟨⟨⟨kind,flat⟩,cash⟩,child⟩ => ⟨kind,cash,child,flat⟩,
    fun ⟨kind,cash,child,flat⟩ => ⟨⟨⟨kind,flat⟩,cash⟩,child⟩⟩

theorem request {ix : Bytes} :
    OwnerDelegate.approved m ix now.time = true ↔
    BankMandate.legitimate (BankMandate.decodeAt ix 8) m now.time :=
  Venue.Owner.permissions _ _ _ _ _

theorem order {ix : Bytes} (tag : ix.take 8 = OwnerGrant.tag) (len : ix.length = 49) :
    OwnerFault.first (checks r now ix [o,m]) =
      (if OwnerContract.Active r o m then
        if BankMandate.legitimate (BankMandate.decodeAt ix 8) m now.time then
          if room m then none else some (.custom 6010)
        else some (.custom 6001)
      else some (.custom 6005)) := by
  rw [OwnerGrant.trace _ _ _ _ _ tag len]
  simp only [OwnerContract.active_iff,available,request]

theorem retirement :
    OwnerFault.first (checks r now OwnerRetire.closeTag [o,m]) =
      (if OwnerContract.Active r o m then
        if empty m then
          if room m then none else some (.custom 6010)
        else some (.custom 6012)
      else some (.custom 6005)) := by
  rw [OwnerRetire.trace]
  simp only [OwnerContract.active_iff,available,clear]

theorem grant (h : Invocation s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (time : s.unixTimestamp.toBitVec.toInt = now.time)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d)) :
    let margin := second s p a d
    let request := BankMandate.decodeAt (message s p [a,d] 49) 8
    Report s (Owner.entry p s)
      (if OwnerContract.Active r (first s p a d) margin then
        if BankMandate.legitimate request margin now.time then
          if room margin then none else some (.custom 6010)
        else some (.custom 6001)
      else some (.custom 6005)) := by
  obtain ⟨link,apart⟩ := inputs h
  exact report (OwnerGrant.agrees link init tag apart h.aligned time) (order tag link.length)

theorem retire (h : Invocation s p a d 8 r)
    (tag : message s p [a,d] 8 = OwnerRetire.closeTag)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d)) :
    let margin := second s p a d
    Report s (Owner.entry p s)
      (if OwnerContract.Active r (first s p a d) margin then
        if empty margin then
          if room margin then none else some (.custom 6010)
        else some (.custom 6012)
      else some (.custom 6005)) := by
  exact report (OwnerRetire.agrees (BankRetire.linked h tag) init ⟨0,0⟩) retirement

end Program.BankFault
