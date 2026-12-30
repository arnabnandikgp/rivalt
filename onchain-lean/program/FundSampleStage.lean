import FundSampleSpace

namespace Program.FundSampleStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace

def saved (s : SvmState) (clk q : Ptr) := s.writeU64 (q+72) (s.readU64 clk)

structure Stage (s t : SvmState) (q : Ptr) (c : RiskWire.Clock) (p : Quotient) : Prop where
  frame : Frame s t
  level : t.stackSp = base s
  quo : WideMemory.value t q = WideDivide.pack p.ticks
  rem : WideMemory.value t (q+16) = WideDivide.pack p.remainder
  den : WideMemory.value t (q+32) = p.denominator
  slot : (t.readU64 (q+72)).toNat = c.slot

variable {s t u : SvmState} {r m a f x i clk : Ptr} {rep terms risk fund prev : Raw}
    {ix : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat}
    (h : Input s r m a f x i clk rep terms risk fund prev ix c)

include h in
theorem save (op : FundRate.Output (FundPremium.alloc (alloc s)) t (buf s) p) :
    (t.readU64 (clk+32)).toBitVec.toInt = c.time ∧ Stage s (saved t clk (buf s)) (buf s) c p := by
  have size := h.space.1
  have low := h.space.2
  have sp := s.stackSp.toNat_lt
  have room := h.size
  have top := h.top
  have atSlot : (buf s+72).toNat = (buf s).toNat+72 := u64_add_ofNat_toNat_noWrap (k := 72) (by omega)
  have eq : t.stackSp = base s := op.tail.level
  have time := h.clock.preserved (t := t) room (by
    intro j lo _
    exact op.tail.keep j (by omega))
  have hold (j : Ptr) (after : s.stackSp.toNat ≤ j.toNat) : (saved t clk (buf s)).mem j = s.mem j := by
    unfold saved
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact op.tail.keep j (by omega)
  have other (j : Nat) (lt : j ≤ 32) :
      WideMemory.value (saved t clk (buf s)) (buf s+UInt64.ofNat j) =
      WideMemory.value t (buf s+UInt64.ofNat j) := by
    have off := u64_add_ofNat_toNat_noWrap (a := buf s) (k := j) (by omega)
    apply WideMemory.unchanged (by unfold WideMemory.Fits;omega)
    intro z _ hi
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have q := other 0 (by decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at q
  refine ⟨time.now,⟨hold,?_,op.tail.quiet⟩,eq,q.trans op.quo,
    (other 16 (by decide)).trans op.rem,(other 32 (by decide)).trans op.den,?_⟩
  · change t.stackSp.toNat ≤ _
    rw [eq];omega
  · rw [saved,SvmState.readU64_writeU64_same,time.slot]

include h in
theorem place (st : Stage s t (buf s) c p) : FundWeight.Place t x (buf s+48) := by
  have hi := h.data.acc.above
  have full := h.room
  have size := h.space.1
  have low := h.space.2
  have sp := s.stackSp.toNat_lt
  have atSum : (buf s+48).toNat = (buf s).toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  constructor <;> try rw [st.level]
  all_goals omega

include h in
theorem result (st : Stage s t (buf s) c p) (out : FundIntegral.Result t u (buf s+48) y) :
    Frame s u ∧ 328 ≤ u.stackSp.toNat ∧ u.stackSp.toNat ≤ (buf s).toNat ∧
      Fields u (buf s) c p y := by
  have size := h.space.1
  have low := h.space.2
  have sp := s.stackSp.toNat_lt
  have full := h.room
  have stage : t.stackSp.toNat+96 = (buf s).toNat := by rw [st.level];exact low
  have pos (j : Nat) (lt : j ≤ 72) :
      (buf s+UInt64.ofNat j).toNat = (buf s).toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  have atSum : (buf s+48).toNat = (buf s).toNat+48 := pos 48 (by decide)
  have atSlot : (buf s+72).toNat = (buf s).toNat+72 := pos 72 (by decide)
  have keep (j : Ptr) (lo : (buf s).toNat+68 ≤ j.toNat) : u.mem j = t.mem j :=
    out.keep j (by omega) (by unfold inSpanNat;omega)
  have top : 328 ≤ u.stackSp.toNat ∧ u.stackSp.toNat ≤ (buf s).toNat := by
    rcases out.level with eq|eq
    · rw [eq];omega
    · rw [eq,u64_sub_toNat_noWrap (by change 32 ≤ _;omega),show (32:UInt64).toNat = 32 by rfl];omega
  have same (j : Nat) (lt : j ≤ 32) :
      WideMemory.value u (buf s+UInt64.ofNat j) = WideMemory.value t (buf s+UInt64.ofNat j) := by
    have off := pos j (by omega)
    apply WideMemory.unchanged (by unfold WideMemory.Fits;omega)
    intro z lo hi
    exact out.keep z (by omega) (by unfold inSpanNat;omega)
  have q := same 0 (by decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at q
  have seen : u.readU64 (buf s+72) = t.readU64 (buf s+72) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j a _ => keep j (by omega))
  refine ⟨⟨fun j above => (keep j (by omega)).trans (st.frame.above j above),by omega,
    out.quiet.trans st.frame.quiet⟩,top.1,top.2,q.trans st.quo,
    (same 16 (by decide)).trans st.rem,(same 32 (by decide)).trans st.den,out.integral,?_,?_⟩
  · have count := out.covered
    rw [UInt64.add_assoc] at count
    exact count
  · rw [seen,st.slot]

end Program.FundSampleStage
