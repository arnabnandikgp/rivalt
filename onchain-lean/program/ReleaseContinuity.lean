import ReleaseFinish

namespace Program.ReleaseContinuity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents ReleaseRoute

/-! Only the two page accounts, the record and the generation in
scratch can change before the final balance pair. Keep both identity
fields and all three financial inputs from before migration. -/
structure Layout (s : SvmState) (b : Slots) (ctx : Ptr) : Prop where
  start : s.stackSp.toNat ≤ (ctx+144).toNat
  order : (ctx+144).toNat+8 ≤ (ctx+328).toNat
  buffer : (ctx+328).toNat+83 ≤ (AccountView.keyPtr b.margin).toNat
  position : (AccountView.dataPtr b.pos).toNat+157 ≤ (AccountView.dataPtr b.record).toNat
  record : (AccountView.dataPtr b.record).toNat+124 ≤ (AccountView.dataPtr b.ledger).toNat

structure Preserved (s t : SvmState) (b : Slots) (ctx : Ptr) (cost : Nat) : Prop where
  charge : t.readU64 (ctx+144) = s.readU64 (ctx+144)
  before : ∀ j : Ptr, (AccountView.keyPtr b.margin).toNat ≤ j.toNat →
    j.toNat < (AccountView.dataPtr b.record).toNat → t.mem j = s.mem j
  ledger : ∀ j : Ptr, inSpanNat (AccountView.dataPtr b.ledger) 76 j → t.mem j = s.mem j
  level : t.stackSp.toNat+cost = s.stackSp.toNat
  slot : t.slot = s.slot

variable {s t : SvmState} {b : Slots} {ctx slot : Ptr} {o m p l : Raw}
    {amount cost : Nat}

theorem protect (z : Layout s b ctx) (endAt : (AccountView.dataPtr b.ledger).toNat+76 ≤ 2^64)
    (level : t.stackSp.toNat+cost = s.stackSp.toNat) (clock : t.slot = s.slot)
    (keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
      j.toNat < (AccountView.dataPtr b.ledger).toNat+76 →
      ¬ inSpanNat (ctx+328+19) 8 j → ¬ inSpanNat (AccountView.dataPtr b.record) 124 j →
      t.mem j = s.mem j)
    (le : (AccountView.keyPtr b.margin).toNat ≤ (AccountView.dataPtr b.pos).toNat) :
    Preserved s t b ctx cost := by
  obtain ⟨_,_,_,_,_⟩ := z
  have pos : (ctx+328+19).toNat = (ctx+328).toNat+19 :=
    TickMemberFrame.upper _ (by omega) 19 (by decide)
  refine ⟨MemBytes.readU64_of_mem_eq (by omega) ?_,?_,?_,level,clock⟩
  · intro j ge lt
    exact keep j (by omega) (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j ge lt
    exact keep j (by omega) (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j x
    unfold inSpanNat at x
    exact keep j (by omega) (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

theorem advance (h : ReleaseMoney.Input s b.margin b.pos ctx (AccountView.dataPtr b.ledger) slot o m p l amount)
    (z : Layout s b ctx) (post : Preserved s t b ctx cost) (room : 240+cost < s.stackSp.toNat)
    (aligned : cost % 8 = 0) :
    ReleaseMoney.Input t b.margin b.pos ctx (AccountView.dataPtr b.ledger) slot o m p l amount := by
  have hdr := h.keys
  have first := hdr.firstEnd
  have mid := hdr.middle
  have second := hdr.secondEnd
  have bound := z.position
  have sz := h.cash.ms
  have len := h.cash.ps
  have ledgerSize := (ReleaseLedger.data h.ledger.size amount).1
  have sp := post.level
  have high := hdr.below
  have align := hdr.align
  have move {q : Ptr} {k : Key} (x : Address.Stored s q k)
      (lo : (AccountView.keyPtr b.margin).toNat ≤ q.toNat)
      (hi : q.toNat+32 ≤ (AccountView.dataPtr b.record).toNat) : Address.Stored t q k := by
    have above := x.above
    refine ⟨by omega,FundEvent.move x.bytes ?_⟩
    intro j ge lt
    rw [width] at lt
    exact post.before j (by omega) (by omega)
  exact ⟨⟨FundEvent.move h.cash.margin (fun j ge lt => post.before j (by omega) (by omega)),
    FundEvent.move h.cash.pos (fun j ge lt => post.before j (by omega) (by omega)),sz,len,h.cash.sep⟩,
    ⟨FundEvent.move h.ledger.image (fun j ge lt => post.ledger j (by unfold inSpanNat;omega)),
    h.ledger.size,h.ledger.admitted,by rw [post.charge,h.ledger.charge]⟩,
    ⟨by omega,by omega,by omega,hdr.clock.trans post.slot.symm,move hdr.first (by omega) (by omega),
      move hdr.second (by omega) (by omega),first,mid,second⟩,h.owner,h.sep,h.low⟩

end Program.ReleaseContinuity
