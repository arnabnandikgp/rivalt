import TickIndex

namespace Program.TickScratch
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents TickIndex

/-! The denominator, magnitude and output occupy consecutive wide
cells. The division needs two further cells below these three. -/
def base (s : SvmState) := s.stackSp-48

structure Space (s : SvmState) (m : Ptr) : Prop where
  room : 80 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ m.toNat
  member : m.toNat+59 ≤ 2^64

structure Cells (b m : Ptr) : Prop where
  atLeast : 32 ≤ b.toNat
  endAt : b.toNat+48 ≤ m.toNat
  weight : Fits (m+43)
  fd : Fits b
  fx : Fits (b+16)
  dx : Apart b (b+16)
  dw : Apart b (m+43)
  xw : Apart (b+16) (m+43)

variable {s u : SvmState} {b m width : Ptr} {x : Venue.Tick.Member}

theorem cells (h : Space s m) : Cells (base s) m ∧ (base s).toNat+48 = s.stackSp.toNat := by
  obtain ⟨room,above,member⟩ := h
  have pos : (base s).toNat = s.stackSp.toNat-48 := by
    rw [base,UInt64.toNat_sub_of_le _ _ (show (48:Ptr) ≤ s.stackSp by
      rw [UInt64.le_iff_toNat_le];change 48 ≤ _;omega)];rfl
  have m43 : (m+43).toNat = m.toNat+43 := u64_add_ofNat_toNat_noWrap (k := 43) (by omega)
  have b16 : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  refine ⟨⟨?_,?_,?_,?_,?_,?_,?_,?_⟩,?_⟩ <;> first | omega | (unfold Fits;omega) | (unfold Apart;omega)

theorem layout (h : Cells b m) (sp : u.stackSp = b) :
    TickQuotient.Layout u (b+32) (b+16) b := by
  have room := h.atLeast
  have high := h.endAt
  have max := m.toNat_lt
  have b16 : (b+16).toNat = b.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have b32 : (b+32).toNat = b.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have low : (TickQuotient.buf u).toNat = b.toNat-32 := by
    rw [TickQuotient.buf,sp,UInt64.toNat_sub_of_le _ _ (show (32:Ptr) ≤ b by
      rw [UInt64.le_iff_toNat_le];exact room)];rfl
  have next : (TickQuotient.buf u+16).toNat = (TickQuotient.buf u).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  refine ⟨by rw [sp];exact room,⟨⟨?_,?_,?_,h.fd,?_,?_,?_,?_,?_⟩,h.fx,?_,?_⟩,?_,?_⟩ <;>
    first | (unfold Fits;omega) | (unfold Apart;omega)

def init (b m size width : Ptr) : SolanaM Unit := do
  Wide.product b size width
  Wide.times b b 1000000
  Wide.abs (b+16) (m+43)

structure Ready (s t : SvmState) (b m width : Ptr) (x : Venue.Tick.Member) : Prop where
  den : value t b = scale x width
  num : value t (b+16) = x.weight.natAbs
  weight : value t (m+43) = value s (m+43)
  sp : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s
  keep : ∀ p, Outside b p → Outside (b+16) p → t.mem p = s.mem p

theorem prepare (h : Linked s m width x) (c : Cells b m) :
    ∃ t, init b m (amount (s.readU64 (m+27))) width s = .ok () t ∧ Ready s t b m width x := by
  obtain ⟨t,product,prod⟩ := WideOperation.product s c.fd (amount (s.readU64 (m+27))) width
  obtain ⟨u,mul,scaled⟩ := WideOperation.times t c.fd b 1000000
  rw [prod.eq,(decode _).2,h.quantity] at scaled
  have bound := (limits h).2
  change Stored t u b (scale x width % 2^128) at scaled
  rw [Nat.mod_eq_of_lt (by omega : scale x width < 2^128)] at scaled
  have first := prod.append scaled
  obtain ⟨v,mag,out⟩ := FundSigned.absolute u c.fx (m+43)
  have same := first.other c.weight c.dw
  rw [same,h.weight] at out
  refine ⟨v,?_,(out.other c.fd (Or.symm c.dx)).trans scaled.eq,out.eq,
    (out.other c.weight c.xw).trans same,out.level.trans first.level,out.quiet.trans first.quiet,
    fun p i j => (out.keep p j).trans (first.keep p i)⟩
  rw [init]
  exact (bind_ok_iff ..).mpr ⟨(),_,product,(bind_ok_iff ..).mpr ⟨(),_,mul,mag⟩⟩

end Program.TickScratch
