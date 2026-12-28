import CollectCredits

namespace Program.CollectPending
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts CollectStores CollectCredits

/-! Derive the updated checkpoint and pending funding from the slot.
The pending funding limit is checked on the resulting signed word. -/
def mark (r a n : Ptr) (neg : Bool) : SolanaM Unit := do
  Wide.times r (a+181) n
  if neg then Wide.negate r r

def compute (p slot r : Ptr) : SolanaM Unit := do
  Wide.add (p+16) (slot+60) (slot+28)
  Wide.sub (p+16) (p+16) r

structure Space (s : SvmState) (slot r : Ptr) : Prop where
  room : 32 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ r.toNat
  next : r.toNat+64 ≤ slot.toNat
  endPos : slot.toNat+76 ≤ 2^64

structure Inputs (s : SvmState) (slot a r n : Ptr) (neg : Bool) (x : Row) : Prop where
  space : Space s slot r
  admitted : Admitted x
  read : CollectLeg.leg s slot = x.leg
  index : FundSigned.signed (value s (a+181)) = x.index
  count : n.toNat = x.leg.q.natAbs
  sign : neg = true ↔ x.leg.q < 0

variable {s t u : SvmState} {p r a n slot : Ptr} {neg : Bool} {x : Row}

theorem packed (s : SvmState) (p : Ptr) {v : Int} (read : FundSigned.signed (value s p) = v) :
    value s p = pack v := by rw [← read,FundSigned.valid _ (WideMemory.size s p)]

theorem checkpoint (h : Inputs s slot a r n neg x) :
    WideOperation.Writes s (mark r a n neg) r (pack (x.leg.q * x.index)) := by
  have fit : Fits r := by have := h.space.next;have := h.space.endPos;unfold Fits;omega
  obtain ⟨t,op,e⟩ := WideOperation.times s fit (a+181) n
  rw [packed _ _ h.index,FundSigned.product] at e
  have eq := flip x.index _ _ _ h.count h.sign
  rw [← eq]
  cases neg
  · exact ⟨t,(bind_ok_iff ..).mpr ⟨(),t,op,rfl⟩,e⟩
  · obtain ⟨u,second,out⟩ := WideOperation.negate t fit r
    rw [e.eq,opposite] at out
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,op,second⟩,e.append out⟩

theorem loaded (h : Inputs s slot a r n neg x)
    (e : Stored s t r (pack (x.leg.q * x.index))) :
    value t (slot+60) = pack x.leg.funding ∧ value t (slot+28) = pack x.leg.checkpoint ∧
    FundSigned.signed (value t (slot+44)) = x.leg.trading := by
  have next := h.space.next
  have endPos := h.space.endPos
  have unchanged (j : Nat) (hi : j ≤ 60) :
      value t (slot+UInt64.ofNat j) = value s (slot+UInt64.ofNat j) := by
    have addr : (slot+UInt64.ofNat j).toNat = slot.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    exact e.other (by unfold Fits;omega) (.inl (by omega))
  refine ⟨packed _ _ ?_,packed _ _ ?_,?_⟩
  · rw [← h.read];exact congrArg FundSigned.signed (unchanged 60 (by decide))
  · rw [← h.read];exact congrArg FundSigned.signed (unchanged 28 (by decide))
  · rw [← h.read];exact congrArg FundSigned.signed (unchanged 44 (by decide))

theorem funding (h : Inputs s slot a r n neg x) (e : Stored s t r (pack (x.leg.q*x.index)))
    (level : p.toNat+32 = s.stackSp.toNat) :
    WideOperation.Writes {t with stackSp := p} (compute p slot r) (p+16) (pack (pending x)) := by
  have top := h.space.above
  have next := h.space.next
  have finish := h.space.endPos
  have addr : (p+16).toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have fit : Fits (p+16) := by unfold Fits;omega
  obtain ⟨f,c,_⟩ := loaded h e
  obtain ⟨v,op,sum⟩ := WideOperation.add {t with stackSp := p} fit (slot+60) (slot+28)
  change Stored _ _ _ ((value t (slot+60) + value t (slot+28)) % 2^128) at sum
  rw [f,c,FundSigned.sum] at sum
  obtain ⟨w,out,sub⟩ := WideOperation.sub v fit (p+16) r
  have cp : value v r = pack (x.leg.q*x.index) :=
    (sum.other (by unfold Fits;omega : Fits r) (.inl (by omega))).trans e.eq
  rw [sum.eq,cp,difference] at sub
  exact ⟨w,(bind_ok_iff ..).mpr ⟨(),_,op,out⟩,sum.append sub⟩

end Program.CollectPending
