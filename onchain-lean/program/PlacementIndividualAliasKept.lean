import PlacementIndividualAliasPrepare
import PlacementIndividualApproval

namespace Program.PlacementIndividualAliasKept
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementIndividualPrefix (Kept header)
open PlacementIndividualCallback (Input)
open PlacementIndividualRequest (Terms)
open PlacementIndividualFrame (Layout)
open PlacementIndividualApproval (request)
open PlacementIndividualAliasFinish (Result)
open PlacementIndividualAliasBase (Base)
open PlacementMarketMove (Room)
open CollectRows (Book)
variable {s t : SvmState} {p len a b x r d u k q dest aux slot now out : Ptr}
    {msg : Bytes} {signing market rec risk st row : Raw} {actor : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {book : Book} {xs : List SerializedAccSpec}

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (room : Room book.p)
    (loc : Layout book p a b x r d q signing market risk)
include c room loc

theorem kept (out : Result s t book xs) :
    Kept t p a b x book.p r d q msg signing market book.m rec risk row actor := by
  have lo := room.low
  have before {addr : Ptr} {bs : Bytes} (im : BytesAt s addr bs)
      (bounds : 0x400000000 ≤ addr.toNat ∧ addr.toNat+bs.length ≤ book.p.toNat) :
      BytesAt t addr bs :=
    FundEvent.move im fun j ge lt => out.keep j (by omega) (.inl (by omega))
  have later {addr : Ptr} {bs : Bytes} (im : BytesAt s addr bs)
      (bound : book.p.toNat+1698 ≤ addr.toNat) : BytesAt t addr bs :=
    FundEvent.move im fun j ge _ => out.keep j (by omega) (.inr (by omega))
  have width : 150 ≤ (header book.m).data.length := by
    simp only [header,List.length_take,c.ml];decide
  have head : BytesAt t book.p (header book.m).data := by
    have start : BytesAt s book.p (header book.m).data := BankWirePair.take c.h.parent 150
    have size : (header book.m).data.length ≤ 150 := by simp [header,List.length_take,Nat.min_le_left]
    exact FundEvent.move start fun j ge lt => out.keep j (by omega) (.inl (by omega))
  refine ⟨later c.im loc.message,⟨before c.h.sign loc.sig,before c.h.listed loc.listing,?_,
    head,later c.h.execution loc.record,
    before c.h.oracle loc.snapshot,c.h.signSize,c.h.marketSize,width,c.h.recordSize,
    c.h.riskSize⟩,later c.order loc.order⟩
  apply AccountImage.keyFrame c.h.actorKey
  intro j bound
  obtain ⟨first,last⟩ := loc.signer
  have size : (UInt64.ofNat j).toNat = j := Nat.mod_eq_of_lt (by omega)
  have pos : (x+UInt64.ofNat j).toNat = x.toNat+j := u64_add_ofNat_toNat_noWrap
    (by have := book.p.toNat_lt;omega)
  exact out.keep _ (by omega) (.inl (by omega))

variable {y : SvmState} {rp rl : Ptr} {depth : Nat}
    (h : Base y s rp xs rl book depth) (space : 3840 ≤ s.stackSp.toNat)
include h space

theorem run (op : request p len q k dest aux a b x book.p r d u slot now book.ctx bump s =
    .ok out t) :
    Terms rt msg signing market book.m rec risk st row actor slot now out ∧
    Result s t book xs := by
  have save (g v) (step : PlacementMarkets.prepare book.ctx book.p k r b s = .ok g v) :=
    PlacementIndividualAliasPrepare.prepared h room space step
  have keep (g v) (step : PlacementMarkets.prepare book.ctx book.p k r b s = .ok g v) :=
    kept c room loc (save g v step)
  obtain ⟨terms,done⟩ :=
    (PlacementIndividualRequest.check (slot:=slot) (now:=now) (t:=t) (out:=out) c keep).mp op
  exact ⟨terms,save _ _ done⟩

end Program.PlacementIndividualAliasKept
