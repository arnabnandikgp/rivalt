import WithdrawHost

namespace Program.WithdrawHandoff
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents
open CashAccountsRead CashEntry CashDecoded CashPlan CashRoute CashReturn CashEffects
open CollectRows CollectBefore CollectPortfolioEnd CollectFundsEnd CollectPoolLocator
open WithdrawBuffers

/-! The collection step has already updated the two accounting
records. Decode the same terms with the new cash allocation, keeping
the signed amount, token references and original slot. -/
variable {s t u z : SvmState} {p : Slots} {d : Layout} {b : Book} {src : Rows}
    {out : Cross.Stage} {bal : Balances} {ix : Bytes} {count : Ptr}

theorem terms (head : CollectLedgerFrame.Front src.m out.margin)
    (ln : out.margin.data.length = 1698) (size : src.l.data.length = 76) (bal : Balances) :
    context (staged src out bal) = context src := by
  have m (i n : Nat) (hi : i+n ≤ 83) :
      Wire.read (settledMargin out bal).data i n = Wire.read src.m.data i n := by
    rw [settledMargin,disjoint64 _ _ _ (by omega) i n (.inl hi),fromHeader head.header (by omega)]
  have la := length64 src.l.data 44 bal.funds.active (by omega)
  have l (i n : Nat) (hi : i+n ≤ 44) :
      Wire.read (posted src.l bal).data i n = Wire.read src.l.data i n := by
    rw [posted,disjoint64 _ _ _ (by omega) i n (.inl (by omega)),
      disjoint64 _ _ _ (by omega) i n (.inl hi)]
  have acc : (settledMargin out bal).account = src.m.account := head.account
  simp only [staged,context,acc,key,byte,m 74 4 (by decide),m 9 1 (by decide),m 8 1 (by decide),
    m 42 32 (by decide),m 10 32 (by decide),m 82 1 (by decide),l 9 1 (by decide),l 8 1 (by decide),
    l 10 32 (by decide),l 42 2 (by decide)]
  rfl

structure State (d : Layout) (s u : SvmState) (p : Slots) (b : Book) (src : Rows)
    (bal : Balances) (out : Cross.Stage) : Prop where
  images : Images u p b.e.runtime (staged src out bal)
  identity : context (staged src out bal) = context src
  funds : balances (staged src out bal) = bal
  held : word (settledMargin out bal) 91 = word src.m 91
  trace : traceOf u = traceOf (OwnerTriple.logged s out.logs)
  sizes : Sized d out.remaining
  data : Data d u out.remaining
  frame : CollectPoolSweep.Frame d s u (mp p) (lp p)
  size : out.margin.data.length = 1698

theorem state (im : Images s p b.e.runtime src) (ord : WithdrawBuffers.Order d p)
    (fr : GovernInput.Frame s t 424) (low : s.stackSp.toNat ≤ 0x400000000)
    (margin : b.m = src.m) (occ : Occupied t p b count)
    (buffers : CollectPoolSweep.Buffers d t p b)
    (h : CollectPrepare.Ordinary b (input src ix true))
    (ready : RowsReady t p b (input src ix true))
    (op : portfolio p (amount ix) count t = .ok () u)
    (ok : CollectPrepare.prepare b (input src ix true) = some (bal,out))
    (top : u.stackSp.toNat ≤ 0x400000000) :
    State d s u p b src bal out := by
  have ptr : b.p = mp p := occ.inputs.marginPtr
  have base : CashStore.Images t b.p (lp p) b.m src.l (balances src) := by
    rw [ptr,margin]
    exact ⟨(GovernInput.after im.m fr).bytes,(GovernInput.after im.l fr).bytes,im.ms,im.ls,
      ord.ml,rfl,rfl,rfl,rfl,rfl,rfl⟩
  obtain ⟨funds,held,head,⟨_,collect⟩,trace,_⟩ := CollectFundsEnd.receipt occ h ready base op ok
  obtain ⟨sizes,data,keep⟩ := CollectPoolSweep.receipt buffers occ h ready op ok
  obtain ⟨_,_,wallet,vault,_⟩ := Cross.collection_exact collect
  rw [ptr] at funds keep
  rw [margin] at head held
  have frame : CollectPoolSweep.Frame d s u (mp p) (lp p) := fun j hj =>
    (keep j hj).trans (fr.keep j (Nat.le_trans low hj.1))
  have len : out.margin.data.length = 1698 := by
    have n := funds.ms
    simp only [settledMargin,write64,Wire.put,List.length_append,List.length_take,List.length_drop,width] at n
    omega
  have silent := fr.trace
  have events : traceOf (OwnerTriple.logged t out.logs) = traceOf (OwnerTriple.logged s out.logs) := by
    simp only [traceOf,OwnerTriple.logged,Prod.mk.injEq] at silent ⊢
    grind
  exact ⟨reloaded frame top ord im funds head.account head.executable,terms head len im.ls _,
    decoded funds vault wallet,held,trace.trans events,sizes,data,frame,len⟩

theorem scalarSpec (st : State d s u p b src bal out) (ord : WithdrawBuffers.Order d p)
    (auth : CashAccounts.authorized b.e.runtime (context src)) (tokens : Tokens src)
    (space : CashPay.Space u p) (runtime : CashPayout.ResponseAt u u p (staged src out bal) (amount ix)) :
    FundSpec.Spec u (scalar p (amount ix) true)
      (∃ endBal, CashEntry.effects bal endBal (amount ix) true)
      (fun z => ∃ endBal, CashEntry.effects bal endBal (amount ix) true ∧
        CashEffects.Effect u z p (staged src out bal) (amount ix) true endBal) := by
  have frame : GovernInput.Frame u u 0 := ⟨rfl,fun _ _ => rfl,rfl⟩
  have terms : CashAccounts.authorized b.e.runtime (context (staged src out bal)) := by
    rw [st.identity];exact auth
  have spec := CashScalar.applied st.images ord.toOrder frame terms tokens
    (CashPayout.transferAt st.images space frame runtime)
  simp only [WithdrawHost.executed,st.funds] at spec
  exact spec

end Program.WithdrawHandoff
