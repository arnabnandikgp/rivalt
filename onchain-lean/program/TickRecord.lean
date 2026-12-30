import TickDispatch

namespace Program.TickRecord
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickPath TickHandoff TickLocationImage

/-! The destination in scratch now has its generation. The record is a
separate input between the member buffers and the optional page accounts. -/
structure Record (s : SvmState) (ctx r : Ptr) (rec : Raw) : Prop where
  image : BytesAt s r rec.data
  size : rec.data.length = 124
  sep : (ctx+328).toNat+83 ≤ r.toNat

structure Live (s : SvmState) (ctx r : Ptr) (rec : Raw) (a b : Site) : Prop where
  recData : Record s ctx r rec
  beforeA : r.toNat+124 ≤ a.p.toNat
  beforeB : r.toNat+124 ≤ b.p.toNat
  prefixBytes : BytesAt s (ctx+328) (locationBytes b.loc)

def update (rec : Raw) (xs : Bytes) := {rec with data := put rec.data 81 xs}

variable {s t : SvmState} {ctx r layout cap : Ptr} {rec : Raw} {xs : Bytes}
  {a b : Site} {c d : Venue.Tick.Cell}

theorem size (sz : rec.data.length = 124) (len : xs.length = 27) :
    (update rec xs).data.length = 124 :=
  (overwrite rec.data xs 81 (by omega)).1.trans sz

theorem widthLocation (loc : Venue.Tick.Location) (g : Nat) :
    (Venue.Tick.location loc g).length = 27 := by
  rw [location,List.length_append,TickLocationImage.length,width]

theorem copy (h : Record s ctx r rec) (bytes : BytesAt s (ctx+328) xs) (len : xs.length = 27) :
    ∃ t, TickDispatch.copy ctx r s = .ok () t ∧ StoreImage.Updated s t r (update rec xs).data ∧
      t.stackSp = s.stackSp := by
  have sep := h.sep
  have sz := h.size
  obtain ⟨op,post⟩ := CreateStore.copy h.image bytes 81 27 len (by decide)
    (by change 81+27 ≤ _;omega) (.inr (by omega))
  exact ⟨_,op,post,rfl⟩

theorem inactive (h : Record s ctx r rec) (orders : Bool)
    (member : BytesAt s (ctx+328) (if orders then 2 :: Creation.zeros 26 else Creation.zeros 27))
    (layout : Ptr) :
    ∃ t, Tick.migrate ctx layout r s = .ok () t ∧
      StoreImage.Updated s t r (update rec (if orders then 2 :: Creation.zeros 26 else Creation.zeros 27)).data ∧
      t.stackSp = s.stackSp := by
  have skip : s.readU8 (ctx+328) ≠ 1 := by
    cases orders
    · have zero := TickMemberTag.head (b := 0) (xs := Creation.zeros 26) member
      rw [zero];decide
    · have pending := TickMemberTag.head (b := 2) (xs := Creation.zeros 26) member
      rw [pending];decide
  rw [TickDispatch.skip skip]
  exact copy h member (by cases orders <;> rfl)

theorem ready (h : TickDispatch.Input s ctx layout cap a b) (z : Live s ctx r rec a b)
    (post : TickTransit.Post s t a b (ctx+328) c d) :
    Record t ctx r rec ∧ BytesAt t (ctx+328) (Venue.Tick.location b.loc d.generation) := by
  have lo := h.pair.dest.lo
  have hi := z.recData.sep
  have endAt := z.recData.image.fits
  have sz := z.recData.size
  have left := z.beforeA
  have right := z.beforeB
  have la := TickCounter.layout h.pair.old.data h.pair.old.size h.pair.old.off
  have lb := TickCounter.layout h.pair.dest.data h.pair.dest.size h.pair.dest.off
  have pos : (ctx+328+19).toNat = (ctx+328).toNat+19 :=
    TickMemberFrame.upper (ctx+328) (by omega) 19 (by decide)
  have len := TickLocationImage.length b.loc
  have same (j : Ptr) (ge : (ctx+328).toNat ≤ j.toNat) (lt : j.toNat < r.toNat+124)
      (out : ¬ inSpanNat (ctx+328+19) 8 j) : t.mem j = s.mem j :=
    post.keep j (by omega) (outsidePage la (by unfold inSpanNat;omega))
      (outsidePage lb (by unfold inSpanNat;omega)) out
  have head : BytesAt t (ctx+328) (locationBytes b.loc) :=
    FundEvent.move z.prefixBytes (fun j ge lt => same j ge (by omega) (by unfold inSpanNat;omega))
  refine ⟨⟨FundEvent.move z.recData.image (fun j ge lt =>
    same j (by omega) (by omega) (by unfold inSpanNat;omega)),sz,hi⟩,
    by rw [location];exact ⟨by rw [List.length_append,len,width];omega,
      Output.join len head.data (Output.word64 post.generation)⟩⟩

end Program.TickRecord
