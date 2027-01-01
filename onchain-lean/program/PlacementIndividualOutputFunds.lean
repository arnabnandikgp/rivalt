import PlacementIndividualOutputBalance

namespace Program.PlacementIndividualOutputFunds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open PlaceBinding (generation)
open CrossApproval (revision)
open PlacementPostingPrice (fee)
open PlacementIndividualOutputBalance (Values)
open IndividualRead (terms)
open RestingBalance (held opened)

variable {s : SvmState} {p cash prior total risk : Ptr} {msg : Bytes} {dst : Raw}
    {pre post : List Portfolio.Row} {x : Portfolio.Row} {restricted : Bool} {cost : Int}

structure Funded (msg : Bytes) (prior risk total : Ptr) : Prop where
  qty : 0 < PlaceTerms.word msg 68
  gen : generation msg ≠ 0
  positive : 0 < fee msg
  sum : prior.toNat + risk.toNat + (fee msg).toNat = total.toNat

/-- Price acceptance supplies the exact unsigned difference used in
portfolio posting. The subtractions cannot wrap. -/
theorem funded (im : BytesAt s p msg) (fmt : PlaceShape.Format msg false)
    (ok : PlacementCharge.Accepted msg cash.toNat prior.toNat pre post x restricted cost total.toNat) :
    cost = ((total-prior-fee msg).toNat : Int) ∧
      Funded msg prior (total-prior-fee msg) total := by
  have len := PlaceShape.fits fmt
  obtain ⟨lo,_,eq,up,_⟩ := PlacementCharge.funded (PlacementCharge.exactQuote.mpr ok)
  have read (i : Nat) (fit : i+8 ≤ msg.length) : (PlaceTerms.word msg i).toNat = Wire.read msg i 8 := by
    rw [PlaceTerms.word,← read64 im i fit,UInt64.ofNat_toNat]
  have feeEq : (fee msg).toNat = Wire.read msg 84 8 := read 84 (by omega)
  rw [PlacementCharge.fee,← feeEq] at eq
  have diff := u64_sub_toNat_noWrap (a:=total) (b:=prior) (by omega)
  have costEq := u64_sub_toNat_noWrap (a:=total-prior) (b:=fee msg) (by omega)
  refine ⟨by omega,?_,?_,?_,by omega⟩
  · have nz := (PlacementPreview.scale ok.2.1.1).1
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,read 68 (by omega)]
    dsimp only [PlacementCharge.lots] at nz
    split at nz <;> omega
  · have gen := ok.2.1.2.2.2.1
    rw [ne_eq,← UInt64.toNat_inj,generation,read 108 (by omega),UInt64.toNat_zero]
    omega
  · have positive := ok.2.1.2.2.2.2.1
    rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,feeEq]
    unfold PlacementCharge.fee at positive
    omega

theorem claim (v : Values dst msg risk) (h : Funded msg prior risk total) :
    opened dst (terms dst) ∧
    held dst (terms dst) = risk.toNat + (fee msg).toNat ∧
    prior.toNat + held dst (terms dst) = total.toNat ∧
    PlacementSiblingRow.decoded dst.data = ⟨word dst 42,risk.toNat + (fee msg).toNat⟩ := by
  have amt : held dst (terms dst) = risk.toNat + (fee msg).toNat := by
    rw [held,v.cost,v.fee];rfl
  refine ⟨?_,amt,?_,?_⟩
  · rw [opened,v.live,v.qty,v.cost,v.initialQty,v.initialRisk]
    exact ⟨rfl,h.qty,UInt64.le_refl _,UInt64.le_refl _⟩
  · rw [amt,← Nat.add_assoc,h.sum]
  · exact congrArg (OrderRights.Claim.mk (word dst 42)) amt

/-- A fresh read uses the stored risk and fee, even if the new
revision has exhausted the counter for the next replacement. -/
theorem available (im : BytesAt s p dst.data) (len : dst.data.length = 390)
    (codec : IndividualRead.Codec dst) (v : Values dst msg risk) (h : Funded msg prior risk total) :
    Individual.available (PackedBytes.atOffset p (terms dst)) (revision msg+1) (generation msg)
      total s = .ok prior s ↔ (revision msg+1).toNat+1 < 2^64 := by
  obtain ⟨live,_,amt,_⟩ := claim v h
  have no : ¬IndividualPrior.Prepared dst := by rw [IndividualPrior.Prepared,v.live];decide
  rw [IndividualPrior.remaining im len codec,IndividualPrior.Prior,RestingBalance.Eligible]
  simp only [no,false_and,false_or,and_true]
  constructor
  · intro valid;exact valid.1.2.1
  · intro room
    exact ⟨⟨v.rev,room,live,v.gen,h.gen,by omega⟩,amt⟩

end Program.PlacementIndividualOutputFunds
