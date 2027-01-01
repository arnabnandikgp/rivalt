import AdlPermitExposure
import AdlPermitWitness
import PlacementClaim
import CancelKeeperBalance

namespace Program.AdlPermitNet
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitExposure
open CollectSequence (bind)
open WideMemory (Fits Stored Apart value)
open WideDivide (pack)
open TickMemberFunds (funds test)
variable {s t u : SvmState} {p a r : Ptr} {ip risk : Raw}

theorem range (leg : Portfolio.validLeg (Venue.Release.leg ip) = true)
    (limits : ActivateBounds.Valid risk) (cash : test (word ip 45) (word ip 149) = true) :
    (equity ip risk).natAbs < 2^127 ∧
      (equity ip risk * 10000 - CancelHealth.maintenance (row ip risk)).natAbs < 2^127 := by
  have ok : PlacementPreview.sound (row ip risk) = true :=
    PlacementPreview.soundIff.mpr ⟨leg,(CollectRates.valid ip risk 0).mp limits⟩
  obtain ⟨gross,eq⟩ := CancelHealth.row ok
  have claim := (PlacementMark.limits ok).1
  have funded := ((TickMemberFunds.exact ..).mp cash).2
  rw [← eq,Portfolio.quantum,equity,CancelHealth.claim]
  omega

/-- Both temporaries are below all account and argument images. -/
structure Frame (s t : SvmState) (p : Ptr) : Prop where
  keep : ∀ j : Ptr, (j.toNat < p.toNat ∨ p.toNat + 32 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem Frame.thenDo (f : Frame s t p) (g : Frame t u p) : Frame s u p :=
  ⟨fun j h => (g.keep j h).trans (f.keep j h),g.level.trans f.level,g.quiet.trans f.quiet⟩

theorem saved {d : Ptr} {n : Nat} (h : Stored s t d n)
    (low : p.toNat ≤ d.toNat) (high : d.toNat ≤ p.toNat+16) : Frame s t p := by
  refine ⟨fun j hj => h.keep j ?_,h.level,h.quiet⟩
  unfold WideMemory.Outside inSpanNat
  omega

structure Images (s : SvmState) (p a r : Ptr) (ip risk : Raw) : Prop where
  src : BytesAt s a ip.data
  riskData : BytesAt s r risk.data
  srcLen : ip.data.length = 157
  riskLen : risk.data.length = 243
  srcLo : p.toNat + 32 ≤ a.toNat
  riskLo : p.toNat + 32 ≤ r.toNat

theorem claim (im : Images s p a r ip risk) (limits : ActivateBounds.Valid risk) :
    WideOperation.Writes s (PlacementTotals.claim p (a+53) r
      (PlacementPortfolio.size (s.readU64 (a+57))) (s.readU64 (r+135))
      (s.readU64 (a+57) ≥ 0x8000000000000000)) p (pack (CancelHealth.claim (row ip risk))) := by
  obtain ⟨src,riskData,len,width,low,high⟩ := im
  have := src.fits
  have := riskData.fits
  have pos : (a+53).toNat = a.toNat+53 := u64_add_ofNat_toNat_noWrap (a:=a) (k:=53) (by omega)
  have leg := BankReleaseWindow.leg src len
  have hp : RiskWire.signed risk.data 135 16 = ActivateProof.pair (s.readU64 (r+135))
      (s.readU64 (r+143)) := ActivateBounds.signed riskData 135 (by omega)
  have hi := ((CollectRates.price _ _).mpr ⟨hp ▸ limits.1,hp ▸ limits.2.1⟩).2.2
  have q : (s.readU64 (a+57)).toBitVec.toInt = (Venue.Release.leg ip).q := by
    rw [← leg,show a+57 = a+53+4 by rw [UInt64.add_assoc];rfl]
    rfl
  have qty := CollectLeg.quantity (s.readU64 (a+57))
  rw [q] at qty
  apply PlacementClaim.run (x:=row ip risk) ⟨by omega,by omega,by omega,by omega⟩
    ⟨leg,FundSigned.decode riskData 181 (by omega)⟩ _ _ qty.2
  · simp only [row,hp,hi,ActivateProof.pair,UInt64.toNat_zero,Portfolio.quantum]
    split <;> omega
  · simpa only [row,CollectLeg.size,CollectLeg.short,decide_eq_true_eq,PlacementPortfolio.size]
      using qty.1

theorem net (im : Images s p a r ip risk) (limits : ActivateBounds.Valid risk) :
    ∃ t, AdlPermitWitness.equity p a r s = .ok () t ∧ Frame s t p ∧
      value t p = pack (equity ip risk) := by
  have low := im.srcLo
  have cap := im.src.fits
  have len := im.srcLen
  have pp : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have fit : Fits p := by unfold Fits;omega
  have fit2 : Fits (p+16) := by unfold Fits;omega
  have sep : Apart (p+16) p := .inr (by omega)
  have same {v : SvmState} (f : Frame s v p) (i : Nat) (hi : i+8 ≤ 157) :
      v.readU64 (a+UInt64.ofNat i) = word ip i :=
    OwnerRead.wordAt (FundEvent.move im.src fun j lo _ => f.keep j (.inr (by omega))) i (by omega)
  obtain ⟨v,op,mark⟩ := claim im limits
  have first : Frame s v p := saved mark (by omega) (by omega)
  obtain ⟨w,prod,payment⟩ := WideOperation.product v fit2 (word ip 45) 1000000000000
  have f : Frame s w p := first.thenDo (saved payment (by omega) (by omega))
  obtain ⟨z,sum,out⟩ := WideOperation.add w fit p (p+16)
  rw [payment.other fit sep,mark.eq,payment.eq,show (1000000000000:Ptr).toNat = 1000000000000 by rfl,
    CancelKeeperBalance.cashValue,FundSigned.sum] at out
  have g := f.thenDo (saved out (by omega) (by omega))
  obtain ⟨y,remop,rem⟩ := WideOperation.set z fit2 (word ip 149) 0
  have h := g.thenDo (saved rem (by omega) (by omega))
  obtain ⟨t,last,done⟩ := WideOperation.add y fit p (p+16)
  have remVal : WideValue.join (word ip 149) 0 = pack ((word ip 149).toNat : Int) := by
    have := (word ip 149).toNat_lt
    simp only [WideValue.join,UInt64.toNat_zero,pack]
    omega
  rw [rem.other fit sep,out.eq,rem.eq,remVal,FundSigned.sum] at done
  refine ⟨t,?_,h.thenDo (saved done (by omega) (by omega)),?_⟩
  · erw [AdlPermitWitness.equity,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind op,bind (RouteRule.wordLoad ..),same first 45 (by decide),bind prod,bind sum,
      bind (RouteRule.wordLoad ..),same g 149 (by decide),bind remop]
    exact last
  · rw [done.eq,equity]
    congr 1
    simp only [CancelHealth.equity,List.map_nil,List.sum_nil,Portfolio.unit,funds,
      Int.natCast_add,Int.natCast_mul]
    omega

theorem deficit (im : Images s p a r ip risk) (limits : ActivateBounds.Valid risk)
    (leg : Portfolio.validLeg (Venue.Release.leg ip) = true)
    (cash : test (word ip 45) (word ip 149) = true) :
    (∃ t, AdlPermitWitness.deficit p a r s = .ok () t ∧ equity ip risk < 0 ∧
      Frame s t p ∧ value t p = (-equity ip risk).toNat) ∨
    (∃ t, AdlPermitWitness.deficit p a r s = .err 6033 t ∧ 0 ≤ equity ip risk ∧ Frame s t p) := by
  obtain ⟨v,op,f,h⟩ := net im limits
  have cap := (range leg limits cash).1
  rw [AdlPermitWitness.deficit,bind op,bind (PlacementDebit.signed h cap)]
  by_cases neg : equity ip risk < 0
  · have := im.srcLo
    have := im.src.fits
    have fit : Fits p := by unfold Fits;omega
    obtain ⟨t,last,out⟩ := WideOperation.negate v fit p
    rw [h,CollectAmounts.opposite,show pack (-equity ip risk) = (-equity ip risk).toNat
      by unfold pack;omega] at out
    rw [decide_eq_true neg]
    exact .inl ⟨t,last,neg,f.thenDo (saved out (by omega) (by omega)),out.eq⟩
  · rw [decide_eq_false neg]
    exact .inr ⟨v,rfl,by omega,f⟩

end Program.AdlPermitNet
