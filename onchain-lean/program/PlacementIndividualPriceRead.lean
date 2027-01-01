import PlacementIndividualApproval
import PlacementCrossQuote

namespace Program.PlacementIndividualPriceRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementIndividualCallback (Input)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment Linked selected marketId)
open PlacementIndividualApproval (request)
open PlacementIndividualRequest (Terms)
open PlacementCrossResult (Output Allowed)
open PlaceIndex (count)
variable {s t v : SvmState} {p len a b x r d u k q dest aux slot now prior target : Ptr}
    {book : Book} {msg : Bytes} {signing market rec risk st row : Raw} {actor : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {i n : Nat} {mid : UInt32}
open PlacementCrossPrefix (spent)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (cost)
open PlacementIndividualPrefix (header)

/-- A present target incurs just the position validation cost. The
other 15 ordinals can each incur both lookup and validation costs. -/
theorem credit (book : Book) (target : Ptr) (lt : target.toNat < n) :
    spent book target n + 192 ≤ 240*n := by
  induction n with
  | zero => omega
  | succ n ih =>
    have small : cost book n ≤ 48 := by unfold cost;split <;> decide
    rw [spent]
    by_cases same : target = ordinal n
    · have := PlacementCrossPrefix.bound book target n
      rw [ite_eq_left same];omega
    · have ne : target.toNat ≠ n := fun eq => same (by rw [ordinal,← eq,UInt64.ofNat_toNat])
      have := ih (by omega)
      rw [ite_eq_right same];omega

theorem space (h : PlacementCrossPrepare.Input book s k r b target mid)
    (ok : Allowed book target) (out : Output book s t target mid i) :
    t.stackSp.toNat + 3648 ≥ s.stackSp.toNat := by
  have := out.level
  have := h.init.cap
  rcases h.selected with miss | hit
  · have small := ok.2.resolve_left (fun ne => ne (UInt64.toNat_inj.mp miss.1))
    have := PlacementCrossPrefix.bound book target (count book.m)
    omega
  · have := credit book target hit.1
    omega

theorem original (h : PlacementCrossPrepare.Input book s k r b target mid)
    (ok : Allowed book target) (out : Output book s t target mid i)
    (j : Nat) (fit : j+8 ≤ 150) :
    loadU64 book.p (UInt64.ofNat j) t = .ok (word book.m j) t := by
  have im := PlacementIndividualHeader.preserved h ok out
  have size : (header book.m).data.length = 150 := by
    rw [header,List.length_take,h.init.site.size];rfl
  have same : (header book.m).data.take 150 = book.m.data.take 150 := by
    simp [header,List.take_take]
  have eq := OwnerRead.wordAt im j (by omega)
  unfold word at eq
  rw [FirmSuffix.readEq same j 8 fit] at eq
  change SvmStep.ok (t.readU64 (book.p+UInt64.ofNat j)) t = _
  rw [eq];rfl

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (env : Environment s book market)
    (loc : Layout book p a b x r d q signing market risk)
include c env loc

theorem source (terms : Terms rt msg signing market book.m rec risk st row actor slot now prior) :
    PlacementCrossQuote.Source s book (marketId market) p d msg risk := by
  obtain ⟨fmt,_,_,_,_,current,route,_⟩ := terms
  have rates : ActivateBounds.Valid risk := current.2.2.2.2.2.2.2.2.2
  have same : Wire.read (msg.drop 28) 35 4 = Wire.read market.data 42 4 := route.1.2.2.2.2
  rw [Wire.read,List.drop_drop] at same
  have depth := env.high
  have low := env.room.low
  have message := loc.message
  obtain ⟨above,apart⟩ := loc.snapshot
  refine ⟨c.im,PlaceShape.fits fmt,?_,c.h.oracle,c.wide,rates,by omega,.inr message,by omega,
    .inl (by rw [← c.wide];exact apart)⟩
  have id : Wire.read market.data 42 4 = (marketId market).toNat := by
    rw [marketId,← read32 c.h.listed 42 (by rw [c.ll];decide),UInt32.ofNat_toNat]
  exact same.trans id

end Program.PlacementIndividualPriceRead
