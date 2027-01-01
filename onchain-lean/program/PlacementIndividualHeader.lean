import PlacementIndividualRequest
import PlacementCrossResult

namespace Program.PlacementIndividualHeader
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

theorem beforeCount (room : PlacementMarketMove.Room book.p) (ok : Allowed book target)
    (choice : Index book target mid s t i) (j : Ptr) (lt : j.toNat < book.p.toNat+150) :
    t.mem j = s.mem j := by
  have selected := choice.selected
  split at selected
  · rename_i missing
    have cap := ok.2.resolve_left (fun ne => ne missing)
    obtain ⟨boundary,insert⟩ := selected
    have le := boundary.1
    have a := room.pos i (by omega)
    obtain ⟨x,y,z,moved,row,tail,size⟩ := insert.result
    have top := room.high
    have c : (book.p+150).toNat = book.p.toNat+150 :=
      u64_add_ofNat_toNat_noWrap (k:=150) (by omega)
    have last := room.pos (count book.m+1) (by omega)
    rw [size.frame j (by unfold inSpanNat;omega),tail.frame j (by unfold inSpanNat;omega),
      row.frame j (by unfold inSpanNat;omega),moved.bytes,ite_eq_right (by omega)]
  · rw [selected.2]

theorem preserved (h : PlacementCrossPrepare.Input book s k r b target mid)
    (ok : Allowed book target) (out : Output book s v target mid i) :
    BytesAt v book.p (header book.m).data := by
  obtain ⟨t,w,done,choice,rfl⟩ := out.history
  have high := h.init.high
  have above := h.room.low
  have pos : (book.ctx+80).toNat = book.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have base : BytesAt t book.p (header book.m).data := BankWirePair.take done.current.site.margin 150
  apply FundEvent.move base
  intro j ge lt
  have len : (header book.m).data.length ≤ 150 := by simp [header,List.length_take,Nat.min_le_left]
  exact (MemBytes.writeU64_mem_outside w (book.ctx+80) j (UInt64.ofNat i)
    (by omega) (by omega)).trans (beforeCount h.room ok choice j (by omega))

end Program.PlacementIndividualHeader
