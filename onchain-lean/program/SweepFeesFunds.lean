import SweepFeesLedger

namespace Program.SweepFeesFunds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open SweepFeesPair (pair sizeOfPair readPair other transferred transferredLen staged stagedLen
  splitLen stagedSeq transferSeq)

theorem insurance (head : header rt b) (ok : accounting b) (fit : bounds b) :
    let z := result b
    funded z = funded b+payout b ∧ iseq z = iseq b+1 ∧
    source z = source b-payout b ∧ physical z = physical b+payout b := by
  obtain ⟨_,_,wide,vw,ww⟩ := widths head
  have cap := ok.2.2.2.2.2.2.2.2
  unfold SweepFeesRule.cap at cap
  have enough := (SweepFeesMath.fit ok).2.1
  have amountEq := SweepFeesMath.amountNat ok
  have room : 84+8 ≤ (write64 b.i.raw.data 76 (word b.i.raw 76+amount b)).length := by
    rw [length64 _ _ _ (by omega)];omega
  let newI := TopUpInsuranceRule.insurance b.ins (amount b)
  change Wire.read newI 76 8 = _ ∧ Wire.read newI 84 8 = _ ∧
    Wire.read (write64 b.w.raw.data 64 (word b.w.raw 64-amount b)) 64 8 = _ ∧
    Wire.read (write64 b.v.raw.data 64 (word b.v.raw 64+amount b)) 64 8 = _
  have im : newI = write64 (write64 b.i.raw.data 76 (word b.i.raw 76+amount b)) 84
      (word b.i.raw 84+1) := rfl
  rw [im,disjoint64 _ _ _ room 76 8 (by decide),read_write64 _ _ _ (by omega),
    read_write64 _ _ _ room,read_write64 _ _ _ (by omega),read_write64 _ _ _ (by omega)]
  refine ⟨?_,?_,?_,?_⟩
  · rw [plus (by rw [wordNat,amountEq];unfold funded at cap;omega),wordNat,amountEq]
  · rw [plus (by rw [wordNat];exact fit.2.1),wordNat];rfl
  · rw [minus (by rw [amountEq,wordNat];exact enough),wordNat,amountEq]
  · rw [plus (by rw [wordNat,amountEq];exact fit.1),wordNat,amountEq]

/-- Read back the post-state bytes. The booking move is internal to the
clearing ledger. Only the paid share crosses the vault boundary. -/
structure Conserved (b z : Bundle) : Prop where
  empty : atoms z = 0
  active : SweepFeesRule.active z + atoms b = SweepFeesRule.active b
  fees : posted z + payout b = posted b + atoms b
  settlement : settled z = settled b
  allocations : allocated z + funded z = allocated b + funded b
  physical : source z + SweepFeesRule.physical z = source b + SweepFeesRule.physical b
  clearing : allocated z ≤ source z
  backing : funded z ≤ SweepFeesRule.physical z
  insurance : funded z = funded b + payout b
  unchanged : SweepFeesRule.physical z - funded z = SweepFeesRule.physical b - funded b
  cap : funded z ≤ SweepFeesRule.cap
  split : protocol z + payout b + accrued z = protocol b + atoms b + accrued b
  remainder : carry z < 4
  quarters : 4*payout b + carry z = 4*accrued b + atoms b + carry b
  cleared : accrued z = 0
  seq : iseq z = iseq b+1 ∧ lseq z = lseq b+1 ∧ fseq z = fseq b+1

theorem conservation (head : header rt b) (keys : SweepFeesRule.set rt b) (ok : accounting b)
    (fit : bounds b) : Conserved b (result b) := by
  obtain ⟨lw,fw,_⟩ := widths head
  obtain ⟨a,l,d,e⟩ := SweepFeesLedger.ledger lw ok fit
  obtain ⟨r,z,c,f⟩ := SweepFeesLedger.fees fw ok fit
  obtain ⟨i,j,w,v⟩ := insurance head ok fit
  obtain ⟨split,quarters,small,paid⟩ := SweepFeesMath.carrySplit ok
  have enough := (SweepFeesMath.fit ok).2.1
  unfold accounting allocated at ok
  refine ⟨SweepFeesLedger.pending keys,?_,?_,d,?_,?_,?_,?_,i,?_,?_,?_,?_,?_,z,j,e,f⟩
  all_goals simp only [allocated,a,l,i,w,v,r,z,c,d,payout] at *
  all_goals omega

/-- A sequence may include new trades between sweeps. Only the three
fee-lane quantities are chained. A prefix totals all newly classified
atoms and all insurance payments up to that point. -/
inductive Prefix : Bundle → Bundle → Nat → Nat → Prop
  | empty (x : Bundle) : Prefix x x 0 0
  | step {first prior next : Bundle} {total paid : Nat} :
      Prefix first prior total paid →
      protocol prior = protocol next → accrued prior = accrued next → carry prior = carry next →
      Conserved next (result next) →
      Prefix first (result next) (total+atoms next) (paid+payout next)

/-- No accumulated rounding loss and no second payment of the initial accrual. -/
theorem everyPrefix {first last : Bundle} {total paid : Nat}
    (h : Prefix first last total paid) :
    protocol last + paid + accrued last = protocol first + total + accrued first ∧
    4*(paid+accrued last)+carry last = 4*accrued first + total + carry first := by
  induction h with
  | empty => omega
  | step _ p a c effect ih =>
    have := effect.split
    have := effect.quarters
    have := effect.cleared
    omega

end Program.SweepFeesFunds
