import CashPlan

namespace Program.CashStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite

/-! Commit reads the physical balance after the call. The active
allocation, individual cash and the two sequence numbers live in
separate records. No other byte belongs to this step. -/
def margin (m : Raw) (b : Balances) := write64 (write64 m.data 83 b.funds.cash) 101 b.marginSeq
def ledger (l : Raw) (b : Balances) := write64 (write64 l.data 44 b.funds.active) 68 b.ledgerSeq

structure Images (s : SvmState) (mp lp : Ptr) (m l : Raw) (b : Balances) : Prop where
  ma : BytesAt s mp m.data
  la : BytesAt s lp l.data
  ms : m.data.length = 1698
  ls : l.data.length = 76
  sep : mp.toNat+1698 ≤ lp.toNat
  cash : word m 83 = b.funds.cash
  active : word l 44 = b.funds.active
  fees : word l 52 = b.funds.fees
  pool : word l 60 = b.funds.settlement
  first : word l 68 = b.ledgerSeq
  second : word m 101 = b.marginSeq

structure Stores (s t : SvmState) (mp lp : Ptr) (xs ys : Bytes) : Prop where
  ma : BytesAt t mp xs
  la : BytesAt t lp ys
  ms : xs.length = 1698
  ls : ys.length = 76
  keep : ∀ j : Ptr, ¬inSpanNat mp 1698 j → ¬inSpanNat lp 76 j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s
  level : t.stackSp = s.stackSp

variable {s t u : SvmState} {mp lp vp : Ptr} {m l : Raw} {b : Balances} {xs ys : Bytes}

theorem Images.init (h : Images s mp lp m l b) : Stores s s mp lp m.data l.data :=
  ⟨h.ma,h.la,h.ms,h.ls,fun _ _ _ => rfl,rfl,rfl⟩

theorem Stores.left (h : Stores s t mp lp xs ys) (sep : mp.toNat+1698 ≤ lp.toNat)
    (i : Nat) (v : UInt64) (fit : i+8 ≤ 1698 := by decide) :
    Stores s (t.writeU64 (mp+UInt64.ofNat i) v) mp lp (write64 xs i v) ys := by
  have w := FundWrite.next (FundWrite.initial h.ma h.ms) i v fit
  exact ⟨w.out.data,w.keep h.la (.inl sep),w.full,h.ls,fun j a b =>
    (w.out.frame j (by rw [w.full];exact a)).trans (h.keep j a b),w.out.quiet.trans h.quiet,h.level⟩

theorem Stores.right (h : Stores s t mp lp xs ys) (sep : mp.toNat+1698 ≤ lp.toNat)
    (i : Nat) (v : UInt64) (fit : i+8 ≤ 76 := by decide) :
    Stores s (t.writeU64 (lp+UInt64.ofNat i) v) mp lp xs (write64 ys i v) := by
  have w := FundWrite.next (FundWrite.initial h.la h.ls) i v fit
  exact ⟨w.keep h.ma (.inr (by rw [h.ms];exact sep)),w.out.data,h.ms,w.full,fun j a b =>
    (w.out.frame j (by rw [w.full];exact b)).trans (h.keep j a b),w.out.quiet.trans h.quiet,h.level⟩

theorem Images.balances (h : Images s mp lp m l b) (vault : s.readU64 (vp+64) = b.funds.vault) :
    CashProof.balances s mp lp vp = b.funds := by
  have ma := h.ms
  have la := h.ls
  have cash : s.readU64 (mp+83) = b.funds.cash := (OwnerRead.wordAt h.ma 83 (by omega)).trans h.cash
  have active : s.readU64 (lp+44) = b.funds.active := (OwnerRead.wordAt h.la 44 (by omega)).trans h.active
  have fees : s.readU64 (lp+52) = b.funds.fees := (OwnerRead.wordAt h.la 52 (by omega)).trans h.fees
  have pool : s.readU64 (lp+60) = b.funds.settlement := (OwnerRead.wordAt h.la 60 (by omega)).trans h.pool
  rw [CashProof.balances,cash,active,fees,pool,vault]

end Program.CashStore
