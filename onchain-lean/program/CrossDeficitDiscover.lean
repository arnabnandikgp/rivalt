import CrossDeficitAttest

namespace Program.CrossDeficitDiscover
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open CrossDeficitRead (pos)
open CrossDeficitPortfolio (snapshot visit)
open CrossDeficitSnapshot (locate authenticate pass Found)
open CrossDeficitBalance (Balance)
open PlacementPreview (sound)
open BankTrace (Silent)
variable {s t u : SvmState} {ctx ma addr : Ptr} {i : Nat}

structure Candidate where
  key : Key
  state : Row
  risk : Row

def directory (rt : Runtime) (b : Bundle) (rest : List Row) (i : Nat) : Option Candidate := do
  let id := market b i
  let (k,_) ← rt.find [Creation.seed "market",id]
  let (sk,_) ← rt.find [Creation.seed "mstate",id]
  let (rk,_) ← rt.find [Creation.seed "risk_snap",did b,id]
  let state ← lookup rest sk
  let risk ← lookup rest rk
  return ⟨k,state,risk⟩

def row (b : Bundle) (i : Nat) (c : Candidate) : Item :=
  ⟨c.state,c.risk,CollectRates.row b.ma.raw c.risk.raw i⟩

abbrev permitted (rt : Runtime) (slot : Ptr) (b : Bundle) (i : Nat) (c : Candidate) :=
  pass rt slot b i c.key c.state c.risk

theorem model (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row) (i : Nat) :
    load rt slot b rest i = (directory rt b rest i).bind (fun c =>
      if permitted rt slot b i c ∧ Portfolio.validLeg (RiskWire.readLeg b.ma.raw i) = true then
        some (row b i c) else none) := by
  have cond (P : Prop) [Decidable P] (x : Item) :
      (if P then some () else failure).bind (fun _ => some x) = if P then some x else none := by
    split <;> rfl
  simp only [directory,load,Bind.bind,Option.bind_assoc,Option.pure_def,Option.bind_some,
    permitted,CrossDeficitSnapshot.quote,guard,cond]
  rfl

theorem quiet (ctx p : Ptr) (f : Found) : Silent (authenticate ctx p f) := by
  unfold authenticate CrossDeficitPortfolio.witness CrossDeficitQuote.verify
    TradeSnapshot.verify TradeSnapshot.profile TradeSnapshot.current TradeSnapshot.limits
  simp only [GovernRole.assoc]
  repeat
    first
    | apply BankTrace.bind (BankTrace.key _ _ _) <;> intro _
    | apply BankTrace.bind (BankTrace.require _ _) <;> intro _
    | apply BankTrace.bind (fun _ => rfl) <;> intro _
  exact fun _ => rfl

theorem badPosition (im : BytesAt s ma b.ma.raw.data)
    (size : 154+96*i+76 ≤ b.ma.raw.data.length) (low : s.stackSp.toNat ≤ ma.toNat)
    (space : 48 ≤ s.stackSp.toNat) (bad : ¬ Portfolio.validLeg (RiskWire.readLeg b.ma.raw i) = true)
    (ctx addr : Ptr) :
    ∃ t, CancelKeeperRow.add (ctx+160) (pos ma i) addr false s = .err 6010 t ∧ traceOf t = traceOf s := by
  have := im.fits
  have place : (pos ma i).toNat = ma.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have area : CollectMagnitudes.Space s (pos ma i) := ⟨space,by omega,by omega⟩
  obtain ⟨mag,negative⟩ := CollectLeg.quantity (s.readU64 (pos ma i+4))
  have sizeEq : (PlacementPortfolio.size (s.readU64 (pos ma i+4))).toNat =
      (CollectLeg.leg s (pos ma i)).q.natAbs := by
    simpa only [CollectLeg.leg,CollectLeg.size,CollectLeg.short,PlacementPortfolio.size,decide_eq_true_eq] using mag
  obtain ⟨v,n,_,fr,op⟩ := CancelKeeperChecked.exactCode area sizeEq negative
  change CancelKeeperRow.position _ _ (decide (_ ≥ _)) _ = _ at op
  rw [CrossDeficitRead.decoded im i size,ite_eq_right bad] at op
  exact ⟨v,by erw [CancelKeeperRow.add,bind (RouteRule.wordLoad ..),refused op],fr.trace⟩

end Program.CrossDeficitDiscover
