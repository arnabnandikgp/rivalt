import ReleaseLedger

namespace Program.ReleaseMoney
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents OwnerDual
open ReleasePayStore

/-! Keep the ledger, running charge and the two account identities
live across the last three account writes. -/
structure Input (s : SvmState) (ma ip ctx lp slot : Ptr) (o m p l : Raw) (amount : Nat) : Prop where
  cash : ReleasePayStore.Input s (AccountView.dataPtr ma) (AccountView.dataPtr ip) m p
  ledger : ReleaseLedger.Input s ctx lp l amount
  keys : OwnerPay.Headers s ma ip m p slot 0
  owner : key m 42 = o.account.key
  sep : (AccountView.dataPtr ip).toNat+157 ≤ lp.toNat
  low : (ctx+144).toNat+8 ≤ (AccountView.dataPtr ma).toNat

structure Paid (s t : SvmState) (ma ip left right seq : Ptr) (m p : Raw) : Prop where
  both : Both s t (AccountView.dataPtr ma) (AccountView.dataPtr ip)
    (parent m right seq).data (position p left).data
  level : t.stackSp = s.stackSp

variable {s t u : SvmState} {ma ip ctx lp slot left right seq : Ptr} {o m p l out : Raw}
    {amount : Nat}

theorem ledger (h : Input s ma ip ctx lp slot o m p l amount)
    (ok : Paid s t ma ip left right seq m p) : ReleaseLedger.Input t ctx lp l amount := by
  have sep := h.sep
  have low := h.low
  have order := h.cash.sep
  obtain ⟨sz,len⟩ := lengths h.cash.ms h.cash.ps left right seq
  have eq : t.readU64 (ctx+144) = s.readU64 (ctx+144) := by
    apply MemBytes.readU64_of_mem_eq (by have := (AccountView.dataPtr ma).toNat_lt;omega)
    intro j ge lt
    exact ok.both.frame j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  exact ⟨FundEvent.move h.ledger.image (fun j ge _ =>
    ok.both.frame j (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)),
    h.ledger.size,h.ledger.admitted,by rw [eq,h.ledger.charge]⟩

theorem header (h : Input s ma ip ctx lp slot o m p l amount)
    (ok : Paid s t ma ip left right seq m p) (post : ReleaseLedger.Post t u lp out) :
    OwnerPay.Prepared s u ma ip m p slot := by
  have sz := (lengths h.cash.ms h.cash.ps left right seq).1
  have pre := OwnerPay.prepared (x := parent m right seq) (y := position p left) h.keys
    (by decide) (by rw [ok.level,Nat.add_zero]) (fun _ _ => rfl) rfl ok.both sz
  have keep {p : Ptr} {k : Key} (stored : Address.Stored t p k) (le : p.toNat+32 ≤ lp.toNat) :
      Address.Stored u p k := by
    refine ⟨by rw [post.level];exact stored.above,FundEvent.move stored.bytes ?_⟩
    intro j ge lt
    rw [width] at lt
    exact post.frame j (by unfold inSpanNat;omega)
  have a := h.keys.firstEnd
  have b := h.cash.sep
  have c := h.keys.secondEnd
  have d := h.sep
  have clock := congrArg (fun q => q.2.1) post.quiet
  exact ⟨⟨by rw [post.level];exact pre.layout.room,by rw [post.level];exact pre.layout.below,
    by rw [post.level];exact pre.layout.aligned⟩,pre.clock.trans clock.symm,post.quiet.trans pre.trace,
    by rw [post.level];exact pre.le,keep pre.first (by omega),keep pre.second (by omega),
    by rw [post.level];exact pre.m,by rw [post.level];exact pre.p,pre.distinct⟩

theorem balances (h : Input s ma ip ctx lp slot o m p l amount)
    (ok : Paid s t ma ip left right seq m p) (post : ReleaseLedger.Post t u lp out) :
    BytesAt u (AccountView.dataPtr ma) (parent m right seq).data ∧
    BytesAt u (AccountView.dataPtr ip) (position p left).data := by
  have sep := h.sep
  have order := h.cash.sep
  obtain ⟨sz,len⟩ := lengths h.cash.ms h.cash.ps left right seq
  exact ⟨FundEvent.move ok.both.left (fun j _ lt => post.frame j (by unfold inSpanNat;omega)),
    FundEvent.move ok.both.right (fun j _ lt => post.frame j (by unfold inSpanNat;omega))⟩

end Program.ReleaseMoney
