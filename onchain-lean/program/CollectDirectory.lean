import CollectSelected

namespace Program.CollectDirectory
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open Governance CollectSelected CollectSerialized

/-! Identify the row returned by the host from the same selected
records. Keep the decoder's Boolean well-formedness condition explicit. -/
variable {s t : SvmState} {p ctx : Ptr} {f : Found} {e : Env} {c : Context}
    {m st risk : Raw} {dir : RiskWire.Directory} {extras : List Raw} {i : Nat} {keys : RiskWire.Keys}

structure Selected (s : SvmState) (p ctx : Ptr) (f : Found) (e : Env) (c : Context)
    (m st risk : Raw) (dir : RiskWire.Directory) (extras : List Raw) (i : Nat)
    (keys : RiskWire.Keys) : Prop where
  addresses : dir c.domainId (RiskWire.marketAt m i) = some keys
  state : RiskWire.lookup extras keys.state = some st
  riskImage : RiskWire.lookup extras keys.risk = some risk
  header : RiskWire.schema e.runtime st 51 [0,125,123,215,95,96,164,194] = true
  market : key st 10 = keys.market
  dataAt : Input s ctx (slot p i) f e c.domain.key keys.market st risk (RiskWire.marketAt m i)

theorem index (im : BytesAt s p m.data) (sz : m.data.length = 1698) (cap : i < 16) :
    s.readU32 (slot p i) = RiskWire.marketAt m i := by
  rw [RiskWire.marketAt,← read32 im (154+96*i) (by omega),UInt32.ofNat_toNat]
  rfl

theorem host (sel : Selected t p ctx f e c m st risk dir extras i keys)
    (x : Portfolio.Row) :
    Cross.inputs e.runtime dir e.clock c m extras i = some x ↔
      Accepted e c.domain.key keys.market st risk (RiskWire.marketAt m i) ∧
      byte risk 242 ≤ 1 ∧ x = CollectRates.row m risk i := by
  simp [Cross.inputs,sel.addresses,RiskWire.load,sel.state,sel.riskImage,sel.header,
    sel.market,Option.bind_eq_some_iff,guard,Accepted,CollectWindow.Current,CollectRates.row,and_assoc]
  grind

theorem resolved (found : locate ctx (slot p i) s = .ok f t)
    (sel : Selected t p ctx f e c m st risk dir extras i keys) (a : Ptr) (y : SvmState) :
    CollectWalk.resolve ctx (slot p i) s = .ok a y ↔
      Accepted e c.domain.key keys.market st risk (RiskWire.marketAt m i) ∧
      a = AccountView.dataPtr f.risk ∧ y = t := by
  rw [CollectSelected.split]
  simp only [Bind.bind,SolanaM.bind,found]
  exact CollectSelected.checked sel.dataAt a y

theorem read (found : locate ctx (slot p i) s = .ok f t)
    (sel : Selected t p ctx f e c m st risk dir extras i keys) (x : Portfolio.Row) :
    Cross.inputs e.runtime dir e.clock c m extras i = some x ↔
      CollectWalk.resolve ctx (slot p i) s = .ok (AccountView.dataPtr f.risk) t ∧
      byte risk 242 ≤ 1 ∧ x = CollectRates.row m risk i := by
  rw [host sel,resolved found sel]
  simp

theorem prepared {r : Ptr} {z : CollectPortfolio.Sums} {k : Nat}
    (found : locate ctx (slot p i) s = .ok f t)
    (sel : Selected t p ctx f e c m st risk dir extras i keys)
    (h : CollectRowTotals.Start t p (AccountView.dataPtr f.risk) ctx r m risk z)
    (cap : i < 16) (prior : CollectPortfolio.Bounded z k) (small : k < 16)
    (canonical : byte risk 242 ≤ 1) :
    FundSpec.Spec s (Collect.prepare ctx (slot p i) r)
      (∃ x, Cross.inputs e.runtime dir e.clock c m extras i = some x ∧ Portfolio.valid x = true)
      (fun y => let x := CollectRates.row m risk i
                CollectFold.Output t y ctx r x (CollectPortfolio.add z x)) := by
  constructor
  · rintro ⟨x,ok,v⟩
    obtain ⟨resolution,_,rfl⟩ := (read found sel x).mp ok
    exact (CollectFold.checked h cap prior small resolution).complete v
  · intro y ok
    obtain ⟨a,u,_,lookup,_⟩ := (CollectConnect.success _ _ _ _ _).mp ok
    obtain ⟨_,rfl,rfl⟩ := (resolved found sel a u).mp lookup
    obtain ⟨v,effect⟩ := (CollectFold.checked h cap prior small lookup).committed ok
    exact ⟨⟨_,(read found sel _).mpr ⟨lookup,canonical,rfl⟩,v⟩,effect⟩

end Program.CollectDirectory
