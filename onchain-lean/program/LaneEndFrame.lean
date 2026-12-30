import LaneEndCapacity

namespace Program.LaneEndFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

/-- Only the three named records past the budget are touched by the
claim-only / closed choice and the common final counter changes. -/
structure Loc where
  m : Ptr
  l : Ptr
  p : Ptr
  first : m.toNat+1698 ≤ l.toNat
  second : l.toNat+191 ≤ p.toNat

structure At (s : SvmState) (a : Ptr) (len : Nat) (x : Raw) : Prop where
  image : BytesAt s a x.data
  size : x.data.length = len

structure Frame (s t : SvmState) (d : Loc) (ma lane pos : Raw) : Prop where
  margin : At t d.m 1698 ma
  book : At t d.l 191 lane
  position : At t d.p 157 pos
  outside : ∀ j, ¬inSpanNat d.m 1698 j → ¬inSpanNat d.l 191 j → ¬inSpanNat d.p 157 j →
    t.mem j = s.mem j
  quiet : traceOf t = traceOf s

variable {d : Loc} {a b : Ptr} {i j : Nat} {x y : Raw}

theorem preserve (im : At t a i x) (change : StoreImage.Updated t u b y.data)
    (sz : y.data.length = j) (apart : a.toNat+i ≤ b.toNat ∨ b.toNat+j ≤ a.toNat) :
    At u a i x :=
  ⟨CreateStore.preserved change im.image (by rw [sz,im.size];exact apart.symm),im.size⟩

theorem margin (f : Frame s t d ma lane pos)
    (change : StoreImage.Updated t u d.m x.data) (sz : x.data.length = 1698) :
    Frame s u d x lane pos := by
  have a := d.first
  have b := d.second
  refine ⟨⟨change.data,sz⟩,preserve f.book change sz (.inr a),
    preserve f.position change sz (.inr (by omega)),?_,change.quiet.trans f.quiet⟩
  intro k m l p
  exact (change.frame k (by rw [sz];exact m)).trans (f.outside k m l p)

theorem book (f : Frame s t d ma lane pos)
    (change : StoreImage.Updated t u d.l x.data) (sz : x.data.length = 191) :
    Frame s u d ma x pos := by
  refine ⟨preserve f.margin change sz (.inl d.first),⟨change.data,sz⟩,
    preserve f.position change sz (.inr d.second),?_,change.quiet.trans f.quiet⟩
  intro k m l p
  exact (change.frame k (by rw [sz];exact l)).trans (f.outside k m l p)

theorem position (f : Frame s t d ma lane pos)
    (change : StoreImage.Updated t u d.p x.data) (sz : x.data.length = 157) :
    Frame s u d ma lane x := by
  have a := d.first
  have b := d.second
  refine ⟨preserve f.margin change sz (.inl (by omega)),preserve f.book change sz (.inl b),
    ⟨change.data,sz⟩,?_,change.quiet.trans f.quiet⟩
  intro k m l p
  exact (change.frame k (by rw [sz];exact p)).trans (f.outside k m l p)

end Program.LaneEndFrame
