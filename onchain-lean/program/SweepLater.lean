import SweepSelected

namespace Program.SweepLater
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry
open CollectFunding CollectPoolLocator WithdrawBuffers
variable {s t u base : SvmState} {ctx a r l cur : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs rows : List Row} {f : Custody.State} {d : Layout} {p : Slots} {b : Book}
    {entries : List Raw} {used : List Key}

variable {m : Raw} {j : Nat}

/- The reference occupies the original 96-byte slots in order. A
settlement writes only three consecutive 16-byte fields. -/
theorem updated (sz : m.data.length = 1698) (lt : i < 16) (v : Rivalt.Risk.Leg) :
    (Cross.updateSlot m i v).data.length = 1698 ∧
    ∀ k, 154+96*i+76 ≤ k → (Cross.updateSlot m i v).data.drop k = m.data.drop k := by
  let data := Cross.enc 16 v.checkpoint ++ Cross.enc 16 v.trading ++ Cross.enc 16 v.funding
  have len : data.length = 48 := by simp [data,Cross.enc,width]
  obtain ⟨full,_,_,tail⟩ := Wire.overwrite m.data data (154+96*i+28) (by omega)
  refine ⟨full.trans sz,?_⟩
  intro k bound
  have e := congrArg (List.drop (k-(154+96*i+76))) tail
  rw [List.drop_drop,List.drop_drop,show 154+96*i+28+data.length+(k-(154+96*i+76)) = k by omega] at e
  exact e

theorem later (sz : m.data.length = 1698) (lt : i < 16) (v : Rivalt.Risk.Leg) (next : i < j) :
    RiskWire.marketAt (Cross.updateSlot m i v) j = RiskWire.marketAt m j ∧
    RiskWire.readLeg (Cross.updateSlot m i v) j = RiskWire.readLeg m j := by
  have keep := (updated sz lt v).2
  simp only [RiskWire.marketAt,RiskWire.readLeg,RiskWire.signed,Wire.read]
  simp only [keep (154+96*j) (by omega),keep (154+96*j+4) (by omega),
    keep (154+96*j+12) (by omega),keep (154+96*j+44) (by omega),
    keep (154+96*j+60) (by omega),keep (154+96*j+28) (by omega)]
  exact ⟨trivial,rfl⟩

theorem parsed (h : CollectRows.Parsed b (positions b) rows) (atRow : rows[i]? = some x) :
    x.market = RiskWire.marketAt b.m i ∧ x.leg = RiskWire.readLeg b.m i := by
  have item := h.member atRow
  simp [CollectRows.load,Cross.inputs,Option.bind_eq_some_iff] at item
  obtain ⟨_,_,hit⟩ := item
  exact ⟨(RiskWire.loaded hit).1,(RiskWire.loaded hit).2.1⟩

end Program.SweepLater
