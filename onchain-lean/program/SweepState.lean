import SweepKeep

namespace Program.SweepState
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectAllocate CollectDebit WideMemory CollectTable

/- The ledger, signed account layout and source portfolio are fixed
through the loop. Each step consumes exactly the head of the suffix. -/
structure Fixed (d : Layout) (p : Slots) (b : Book) (f : Custody.State) (total : Nat) : Prop where
  order : WithdrawBuffers.Order d p
  base : (lp p).toNat+76 ≤ d.base
  sep : b.p.toNat+1698 ≤ (lp p).toNat
  low : 0x400000000 ≤ b.p.toNat
  ptr : b.p = mp p
  ceiling : b.ctx.toNat+1440 ≤ 0x400000000
  limit : positions b ≤ 16
  cap : b.xs.length ≤ 64
  distinct : (b.xs.map (·.account.key)).Nodup
  sizes : Sized d b.xs
  width : ∀ i, i < positions b → ∀ a ∈ b.xs,
    a.account.key = (b.keys i).settlement → a.data.length = 88
  directory : ∀ i, i < positions b → b.dir b.c.domainId (RiskWire.marketAt b.m i) = some (b.keys i)
  backed : Custody.backed f = true
  funded : billed total ≤ f.cash.toNat

structure Live (d : Layout) (p : Slots) (b : Book) (f : Custody.State) (total : Nat)
    (s : SvmState) (st : Cross.Stage) (i prior : Nat) (xs : List Row) : Prop where
  window : Window d p b s st xs
  level : s.stackSp.toNat ≤ b.ctx.toNat
  space : 368*xs.length ≤ s.stackSp.toNat
  pointers : Pointers s b.ctx p
  program : Address.Stored (input s) p.pid b.e.runtime.clearing
  domain : Address.Stored (input s) (AccountView.keyPtr p.d) b.c.domain.key
  owner : Address.Stored (input s) (AccountView.keyPtr p.m) b.c.margin.key
  margin : BytesAt s b.p st.margin.data
  len : st.margin.data.length = 1698
  paid : Paid s b.ctx prior
  allocated : Allocation s (lp p) f prior
  sum : value s (b.ctx+80) = total
  tally : prior + (debt xs).toNat = total
  count : i + xs.length = positions b
  cells : ∀ j y, xs[j]? = some y → SlotData s (cell b (i+j)) y
  links : ∀ j y, xs[j]? = some y → y.market = RiskWire.marketAt b.m (i+j) ∧
    y.market = RiskWire.marketAt st.margin (i+j) ∧ y.leg = RiskWire.readLeg st.margin (i+j)

theorem address (fixed : Fixed d p b f total) (lt : i < positions b) :
    (cell b i).toNat = b.ctx.toNat+160+80*i ∧ b.ctx.toNat+160 ≤ (cell b i).toNat ∧
      (cell b i).toNat+80 ≤ 0x400000000 := by
  have top := fixed.ceiling
  have cap := fixed.limit
  have start : (cell b i).toNat = b.ctx.toNat+(160+80*i) := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨by omega,by omega,by omega⟩

theorem debtStep (x : Row) (xs : List Row) :
    (debt (x::xs)).toNat = (due x).toNat + (debt xs).toNat := by
  have nn := nonnegative xs
  have pos : 0 ≤ due x := Int.le_max_left _ _
  simp only [debt,List.map_cons,List.sum_cons] at *
  omega

end Program.SweepState
