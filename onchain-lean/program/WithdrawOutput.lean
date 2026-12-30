import WithdrawHandoff

namespace Program.WithdrawOutput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents
open CashAccountsRead CashEntry CashDecoded CashPlan CashRoute CashReturn CashEffects
open CollectRows CollectBefore CollectPortfolioEnd CollectFundsEnd CollectPoolLocator
open WithdrawBuffers WithdrawHandoff

/-! The scalar code overwrites previously posted amounts. The
one-shot renderer writes the final values directly into the original
records. Both must give identical bytes, including the fee word. -/
theorem parts (bs : Bytes) (i : Nat) (n : Ptr) (len : i+8 ≤ bs.length) :
    (write64 bs i n).take i = bs.take i ∧
    (write64 bs i n).drop (i+8) = bs.drop (i+8) ∧
    (write64 bs i n).take (i+8) = bs.take i ++ encode 8 n.toNat := by
  obtain ⟨_,left,mid,right⟩ := overwrite bs (encode 8 n.toNat) i (by rw [width];exact len)
  rw [width] at mid right
  exact ⟨left,right,by rw [write64,List.take_add,left,mid]⟩

theorem twice (bs : Bytes) (i : Nat) (n m : Ptr) (len : i+8 ≤ bs.length) :
    write64 (write64 bs i n) i m = write64 bs i m := by
  obtain ⟨left,right,_⟩ := parts bs i n len
  simp only [write64,Wire.put,width] at left right ⊢
  rw [left,right]

theorem ledgerParts (bs : Bytes) (bal : Balances) (len : bs.length = 76) :
    writeLedger bs bal = bs.take 44 ++ encode 8 bal.funds.active.toNat ++
      (bs.drop 52).take 8 ++ encode 8 bal.funds.settlement.toNat ++ encode 8 bal.ledgerSeq.toNat := by
  let a := write64 bs 44 bal.funds.active
  let b := write64 a 60 bal.funds.settlement
  have la : a.length = 76 := (length64 _ _ _ (by omega)).trans len
  have lb : b.length = 76 := (length64 _ _ _ (by omega)).trans la
  obtain ⟨_,tail,head⟩ := parts bs 44 bal.funds.active (by omega)
  have ha : a.take 60 = bs.take 44 ++ encode 8 bal.funds.active.toNat ++ (bs.drop 52).take 8 := by
    rw [show 60 = 44+8+8 by rfl,List.take_add (i := 44+8) (j := 8)]
    unfold a
    rw [head,tail]
  have hb : b.take 68 = a.take 60 ++ encode 8 bal.funds.settlement.toNat :=
    (parts a 60 bal.funds.settlement (by omega)).2.2
  change Wire.put b 68 (encode 8 bal.ledgerSeq.toNat) = _
  rw [Wire.put,hb,ha,width,show b.drop (68+8) = [] from List.drop_of_length_le (by omega),List.append_nil]

theorem ledger (x : Raw) (bal endBal : Balances) (len : x.data.length = 76) :
    writeLedger (posted x bal).data endBal = writeLedger x.data endBal := by
  let a := write64 x.data 44 bal.funds.active
  have la : a.length = 76 := (length64 _ _ _ (by omega)).trans len
  have lb : (posted x bal).data.length = 76 := (length64 a 60 _ (by omega)).trans la
  obtain ⟨one,two,_⟩ := parts x.data 44 bal.funds.active (by omega)
  have same : (posted x bal).data.take 60 = a.take 60 :=
    (parts a 60 bal.funds.settlement (by omega)).1
  have front := congrArg (List.take 44) same
  have fees := congrArg (fun bs : Bytes => (bs.drop 52).take 8) same
  simp only [List.take_take,List.drop_take,Nat.min_eq_left (by decide : 44 ≤ 60),
    Nat.min_eq_left (by decide : 8 ≤ 60-52)] at front fees
  rw [ledgerParts _ _ lb,ledgerParts _ _ len,front,fees]
  unfold a
  rw [one,two]

structure Effect (d : Layout) (s z : SvmState) (p : Slots) (src : Rows) (out : Cross.Stage)
    (n : Ptr) (endBal : Balances) : Prop where
  margin : BytesAt z (mp p) (CashStore.margin out.margin endBal)
  ledger : BytesAt z (lp p) (writeLedger src.l.data endBal)
  wallet : BytesAt z (AccountView.dataPtr p.w) (write64 src.w.data 64 endBal.wallet)
  vault : BytesAt z (AccountView.dataPtr p.v) (write64 src.v.data 64 endBal.funds.vault)
  remaining : Data d z out.remaining
  logs : z.logs = (OwnerTriple.logged s (out.logs ++ [CashHost.log src n s.slot true endBal])).logs
  call : ∃ inv c, z.cpiTrace = s.cpiTrace ++ [inv] ∧ z.cpiCalls = s.cpiCalls ++ [c] ∧
    CashCall.Matches c (CashEntry.request (context src) n true)
  keep : ∀ j : Ptr, CollectPoolSweep.Protected d (mp p) (lp p) j →
    ¬inSpanNat (lp p) 76 j → ¬inSpanNat (AccountView.dataPtr p.v) 165 j →
    ¬inSpanNat (AccountView.dataPtr p.w) 165 j → z.mem j = s.mem j

variable {d : Layout} {s u z : SvmState} {p : Slots} {b : Book} {src : Rows}
    {bal endBal : Balances} {out : Cross.Stage} {n : Ptr}

theorem effect (st : State d s u p b src bal out) (ord : WithdrawBuffers.Order d p)
    (len : src.l.data.length = 76) (low : u.stackSp.toNat ≤ 0x400000000)
    (post : CashEffects.Effect u z p (staged src out bal) n true endBal) :
    Effect d s z p src out n endBal := by
  have trace := st.trace
  simp only [traceOf,OwnerTriple.logged,Prod.mk.injEq] at trace
  refine ⟨?_,?_,post.wallet,post.vault,?_,?_,?_,?_⟩
  · have ma := post.margin
    simp only [staged,CashStore.margin,settledMargin,twice out.margin.data 83 _ _ (by have := st.size;omega)] at ma
    exact ma
  · rw [← ledger src.l bal endBal len]
    exact post.ledger
  · have ml := ord.ml
    have lv := ord.lv
    have vw := ord.vw
    have wk := ord.wk
    have high := ord.rest
    have above := ord.wallet.keep _ (Nat.le_refl _) (by omega)
    have ge := above.1
    intro x hx
    apply CollectLogFrame.transport (st.data x hx)
    intro j left right
    have sz := st.sizes x hx
    have after := d.low x.account.key (by omega)
    exact post.keep _ (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · rw [post.logs,st.identity,trace.2.1]
    simp only [OwnerTriple.logged,CashHost.log,trace.2.2.1,List.map_append,List.append_assoc]
  · have calls := post.calls
    rw [st.identity,trace.2.2.2.1,trace.2.2.2.2.1] at calls
    exact calls
  · intro j prot l v w
    exact (post.keep j (Nat.le_trans low prot.1) prot.2.1 l v w).trans (st.frame j prot)

end Program.WithdrawOutput
