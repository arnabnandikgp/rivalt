import PlacementIndividualHeader

namespace Program.PlacementIndividualFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open IndividualIdentity (Identified seeds)
open IndividualPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k q dest aux slot now out gen : Ptr}
    {msg : Bytes} {signing market ma rec risk st row : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {prepare : SolanaM Ptr}

open PlacementIndividualPrefix (Kept)

open PlacementIndividualCallback (Input read checked)

open CollectRows (Book)
open PlacementCrossFinish (Index posted)
open PlacementCrossResult (Output Allowed)
open PlacementIndividualPrefix (header)
open PlaceIndex (count)
variable {book : Book} {v w : SvmState} {i : Nat} {target : Ptr} {mid : UInt32}

/-- The fixed slots precede the margin. The record, destination and
instruction follow it. Only the first 150 margin bytes are read again. -/
structure Layout (book : Book) (p a b x r d q : Ptr)
    (signing market risk : Raw) : Prop where
  signer : 0x400000000 ≤ x.toNat ∧ x.toNat+32 ≤ book.p.toNat
  sig : 0x400000000 ≤ a.toNat ∧ a.toNat+signing.data.length ≤ book.p.toNat
  listing : 0x400000000 ≤ b.toNat ∧ b.toNat+market.data.length ≤ book.p.toNat
  snapshot : 0x400000000 ≤ d.toNat ∧ d.toNat+risk.data.length ≤ book.p.toNat
  record : book.p.toNat+1698 ≤ r.toNat
  order : book.p.toNat+1698 ≤ q.toNat
  message : book.p.toNat+1698 ≤ p.toNat

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (h : PlacementCrossPrepare.Input book s k r b target mid)
    (loc : Layout book p a b x r d q signing market risk)
include c h loc

theorem kept (ok : Allowed book target) (out : Output book s t target mid i) :
    Kept t p a b x book.p r d q msg signing market book.m rec risk row actor := by
  have lo := h.room.low
  have hi := h.init.high
  have before {addr : Ptr} {bs : Bytes} (im : BytesAt s addr bs)
      (bounds : 0x400000000 ≤ addr.toNat ∧ addr.toNat+bs.length ≤ book.p.toNat) :
      BytesAt t addr bs :=
    FundEvent.move im fun j ge lt => out.keep j (by omega) (.inl (by omega))
  have later {addr : Ptr} {bs : Bytes} (im : BytesAt s addr bs)
      (bound : book.p.toNat+1698 ≤ addr.toNat) : BytesAt t addr bs :=
    FundEvent.move im fun j ge _ => out.keep j (by omega) (.inr (by omega))
  have width : 150 ≤ (header book.m).data.length := by
    simp only [header,List.length_take,c.ml];decide
  refine ⟨later c.im loc.message,⟨before c.h.sign loc.sig,before c.h.listed loc.listing,?_,
    PlacementIndividualHeader.preserved h ok out,later c.h.execution loc.record,
    before c.h.oracle loc.snapshot,c.h.signSize,c.h.marketSize,width,c.h.recordSize,
    c.h.riskSize⟩,later c.order loc.order⟩
  apply AccountImage.keyFrame c.h.actorKey
  intro j bound
  obtain ⟨first,last⟩ := loc.signer
  have size : (UInt64.ofNat j).toNat = j := Nat.mod_eq_of_lt (by omega)
  have pos : (x+UInt64.ofNat j).toNat = x.toNat+j := u64_add_ofNat_toNat_noWrap
    (by have := book.p.toNat_lt;omega)
  exact out.keep _ (by omega) (.inl (by omega))

theorem prepared (run : PlacementMarkets.prepare book.ctx book.p k r b s = .ok gen t) :
    Kept t p a b x book.p r d q msg signing market book.m rec risk row actor := by
  obtain ⟨ok,_,_,out⟩ := PlacementCrossResult.committed h run
  exact kept c h loc ok out

end Program.PlacementIndividualFrame
