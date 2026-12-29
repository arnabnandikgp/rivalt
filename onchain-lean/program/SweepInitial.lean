import SweepStart

namespace Program.SweepInitial
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

open SweepWindow CollectAllocate CollectDebit WideMemory CollectTable
open SweepWindow SweepState SweepHeaders CollectPoolSweep CollectPrepare
variable {count amount : Ptr} {v : Int} {cs : List Collection} {q : Input}

structure LayoutFacts (d : Layout) (s : SvmState) (p : Slots) (b : Book) (q : Input) : Prop where
  order : WithdrawBuffers.Order d p
  buffers : Buffers d s p b
  headers : ∀ tok, CollectSearch.Entry s p.tok tok →
    SafeList d p (CollectSearch.following p.tok tok) b.xs
  width : ∀ i, i < positions b → ∀ a ∈ b.xs,
    a.account.key = (b.keys i).settlement → a.data.length = 88
  directory : ∀ i, i < positions b → b.dir b.c.domainId (RiskWire.marketAt b.m i) = some (b.keys i)
  owner : Address.Stored (input s) (AccountView.keyPtr p.m) b.c.margin.key
  ledger : Allocation s (lp p) q.balances.funds 0
  space : 1440 + (304+368)*16 ≤ s.stackSp.toNat

theorem initial (h : LayoutFacts d s p b q)
    (occ : Occupied s p b count) (ordinary : Ordinary b q)
    (pre : Before s t u p b q.amount rows v cs) :
    Fixed d p b q.balances.funds (debt rows).toNat ∧
      Live d p b q.balances.funds (debt rows).toNat u (start b) 0 0 rows := by
  obtain ⟨init,ctx,ptr,paid,cursor,stable⟩ := SweepStart.first occ pre
  have bank := CollectPoolSweep.initial h.buffers occ pre
  obtain ⟨boot,_,ok,mem⟩ := pre
  have key := prefixOf ok
  have reg := CollectFirstSet.register init key mem
  have length := ok.1.size
  have depth := mem.depth
  have top := occ.inputs.low
  have room := h.space
  have level := boot.frame.level
  have cap := init.cap
  have cash := ok.2
  unfold evaluate at cash
  rw [← ordinary.cash] at cash
  have funded := (CollectFunding.available cash).1
  have cfg : Fixed d p b q.balances.funds (debt rows).toNat :=
    ⟨h.order,h.buffers.base,h.buffers.sep,occ.inputs.above,occ.inputs.marginPtr,by omega,cap,
      occ.inputs.max,occ.inputs.distinct,h.buffers.sizes,h.width,h.directory,ordinary.backed,funded⟩
  have sep : b.p.toNat+1698 ≤ (lp p).toNat := cfg.sep
  have low := cfg.low
  have ledger := CollectLedgerFrame.preserve h.ledger
    (Nat.le_trans h.order.lv (Nat.le_of_lt (AccountView.dataPtr p.v).toNat_lt))
    (t := u) (fun j ge _ => stable j (by omega))
  have sum := (CollectPortfolio.exactSums rows key.valid CollectPortfolio.zero).1
  change ((CollectPortfolio.total rows).owed : Int) = (0 : Nat) + debt rows at sum
  refine ⟨cfg,⟨⟨bank,?_,mem.site.view.tab,reg⟩,mem.site.view.lo,by omega,ptr,
    held stable occ.inputs.id,held stable occ.inputs.domain,held stable h.owner,
    mem.site.margin,mem.site.size,paid,ledger,?_,by simp,by omega,?_,?_⟩⟩
  · obtain ⟨tok,entry,eq⟩ := boot.cursor
    rw [cursor,eq]
    exact h.headers tok entry
  · rw [mem.sums.owed];omega
  · intro j y hy
    rw [Nat.zero_add]
    exact mem.data j y hy
  · intro j y hy
    rw [Nat.zero_add]
    have item := SweepLater.parsed ok.1 hy
    exact ⟨item.1,item⟩

def Responses (s : SvmState) (p : Slots) (b : Book) (amount : Ptr) :=
  ∀ t u rows v cs, Before s t u p b amount rows v cs → SweepInduction.Service u b p rows

theorem ready (h : LayoutFacts d s p b q) (occ : Occupied s p b count)
    (ordinary : Ordinary b q) (svc : Responses s p b q.amount) :
    CollectPortfolioEnd.RowsReady s p b q := by
  intro t u rows v cs pre
  obtain ⟨cfg,live⟩ := initial h occ ordinary pre
  exact SweepInduction.beginSweep cfg live (svc _ _ _ _ _ pre)

end Program.SweepInitial
