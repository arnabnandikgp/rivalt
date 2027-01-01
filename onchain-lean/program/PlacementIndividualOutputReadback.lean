import PlacementIndividualOutputFunds

namespace Program.PlacementIndividualOutputReadback
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open PlaceWritten (Sources)
open PlaceBinding (generation)
open CrossApproval (revision)
open PlacementPostingPrice (fee)
open PlacementIndividualOutputHeader (row Identity identity)
open PlacementIndividualOutputIntent (offset identified)
open PlacementIndividualOutputBalance (Values values)
open PlacementIndividualOutputFunds (Funded funded claim available)
open IndividualRead (terms)
open RestingBalance (held opened)

variable {s t : SvmState} {p ix m r x cash prior risk total : Ptr} {msg : Bytes}
    {margin financial signer : Key} {old : Raw} {rt : StartRule.Runtime}
    {pre post : List Portfolio.Row} {leg : Portfolio.Row} {restricted : Bool} {cost : Int}

structure Result (s t : SvmState) (p : Ptr) (rt : StartRule.Runtime) (old dst : Raw)
    (msg : Bytes) (margin financial signer : Key) (prior risk total : Ptr) : Prop where
  receipt : PlaceReceipt.Result s t p dst.data (terms dst) total
  size : dst.data.length = 390
  market : Wire.read dst.data 148 4 = Wire.read msg 63 4
  identity : Identity dst old margin financial signer
  address : IndividualIdentity.Identified rt margin dst
  values : Values dst msg risk
  funds : Funded msg prior risk total
  live : opened dst (terms dst)
  heldExact : held dst (terms dst) = risk.toNat + (fee msg).toNat
  totalExact : prior.toNat + held dst (terms dst) = total.toNat
  claim : PlacementSiblingRow.decoded dst.data = ⟨word old 42,risk.toNat + (fee msg).toNat⟩
  next : Individual.available (PackedBytes.atOffset p (terms dst)) (revision msg+1) (generation msg)
    total t = .ok prior t ↔ (revision msg+1).toNat+1 < 2^64

theorem readback (fmt : PlaceShape.Format msg false) (policy : PlaceTerms.Policy msg)
    (len : old.data.length = 390) (valid : IndividualIdentity.Identified rt margin old)
    (h : Funded msg prior risk total)
    (out : PlaceReceipt.Result s t p (row old msg margin financial signer risk).data
      (201+PlaceShape.rows msg*44) total) :
    Result s t p rt old (row old msg margin financial signer risk) msg margin financial signer
      prior risk total := by
  let dst := row old msg margin financial signer risk
  have size : dst.data.length = 390 := PlacementIndividualOutput.length len fmt policy ..
  have id := identity old msg margin financial signer risk
  have addr : IndividualIdentity.Identified rt margin dst := identified fmt policy len valid
  have fields : Values dst msg risk := values fmt
  obtain ⟨live,amt,sum,read⟩ := claim fields h
  rw [id.id] at read
  refine ⟨?_,size,PlacementIndividualOutputIntent.market fmt,id,addr,fields,h,live,amt,sum,read,available out.bytes size addr.1 fields h⟩
  rw [offset fmt]
  exact out

/-- This is the actual output call after the portfolio book. Its price
premise is the full before-and-after admission relation. -/
theorem committed (src : Sources s p m (r+10) x ix margin financial signer msg)
    (order : FundBuffer.Source s p old.data) (size : old.data.length = 390)
    (above : 0x400000000 ≤ p.toNat) (fmt : PlaceShape.Format msg false)
    (policy : PlaceTerms.Policy msg) (room : 232 ≤ s.stackSp.toNat)
    (valid : IndividualIdentity.Identified rt margin old)
    (price : PlacementCharge.Accepted msg cash.toNat prior.toNat pre post leg restricted cost total.toNat) :
    let charge := total-prior-fee msg
    cost = (charge.toNat : Int) ∧
      ∃ t, PlacementOutput.write p ix m r x (word old 42) (generation msg) (revision msg+1)
        charge total (byte old 9) false s = .ok () t ∧
        Result s t p rt old (row old msg margin financial signer charge)
          msg margin financial signer prior charge total := by
  obtain ⟨exactCost,covered⟩ := funded src.message fmt price
  obtain ⟨t,op,out⟩ := PlacementIndividualOutput.persist src order size above fmt policy room
    (word old 42) (generation msg) (revision msg+1) (total-prior-fee msg) total (byte old 9)
  exact ⟨exactCost,t,op,readback fmt policy size valid covered out⟩

variable {dst : Raw} (result : Result s t p rt old dst msg margin financial signer prior risk total)
include result

/-- Run the actual row decoder on the committed memory. The returned
claim is exactly the increase in total reservations from the retained
balance, independently of room for another revision. -/
theorem Result.amount :
    (Individual.fields p >>= PackedRead.amount) t = .ok (total-prior) t := by
  have read : Individual.fields p t = .ok (PackedBytes.atOffset p (terms dst)) t :=
    (IndividualRead.fields result.receipt.bytes result.size).mpr ⟨result.address.1,rfl,rfl⟩
  have room := IndividualRead.room result.address.1
  rw [← result.size] at room
  have sum := result.totalExact
  rw [CollectSequence.bind read,RestingBalance.decode result.receipt.bytes room]
  exact ⟨result.live,by rw [u64_sub_toNat_noWrap (by omega)];omega,rfl⟩

theorem Result.matchesOrder {rec market signing : Raw} (link : financial = key rec 10)
    (domain : RouteRule.Domain (msg.drop 28) signing market) :
    IndividualPrior.Matches dst rec market (revision msg+1) := by
  have which := domain.2.2.2.2
  rw [Wire.read,List.drop_drop] at which
  exact ⟨result.values.rev,.inr ⟨result.identity.market.trans link,result.market.trans which⟩⟩

end Program.PlacementIndividualOutputReadback
