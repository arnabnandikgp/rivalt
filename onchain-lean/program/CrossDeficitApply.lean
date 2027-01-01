import CrossDeficitGateResult

namespace Program.CrossDeficitApply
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
open CrossDeficitPlan (Track fresh next gate)
open CrossDeficitRead (Images pos magnitude negative)
open CrossDeficitGateResult (Posted events)
open CrossDeficitEligibility (Current)
open CrossDeficitDiscount (flag update)
open CrossDeficitHold (prepare hold visit)
open CrossDeficitPortfolio (riskAccount)
open WideMemory (value)
open WideDivide (pack)
open CrossDeficitPrepare (net)
open AdlPermitNet (Frame)
open OwnerTriple (logged)
variable {s t u v : SvmState} {ctx ma session r len : Ptr} {a : Track} {ls : List Nat} {i : Nat}

abbrev price (u : SvmState) (r : Ptr) := u.readU64 (dataPtr r+135)

structure Fetch (s u : SvmState) (ctx ma : Ptr) (i : Nat) (r : Ptr) (b : Bundle) (x : Item) : Prop where
  small : i < 16
  cursor : inputAddr (pos ma i) 96 s = .ok (pos ma i) s
  account : riskAccount ctx (pos ma i) s = .ok r u
  quiet : traceOf u = traceOf s
  read : Images u (ctx+112) ma (dataPtr r) b x i

abbrev delta (u : SvmState) (ctx p r : Ptr) :=
  prepare (ctx+112) p (dataPtr r) (magnitude u p) (price u r) (negative u p)

abbrev adjust (u : SvmState) (ctx p r : Ptr) :=
  update (ctx+80) p (dataPtr r) (magnitude u p) (price u r) (negative u p)

theorem parts (h : Fetch s u ctx ma i r b x) (session : Ptr) :
    visit ctx ma session (UInt64.ofNat i) s = (do
      delta u ctx (pos ma i) r
      hold ctx session (pos ma i) r
      adjust u ctx (pos ma i) r : SolanaM Unit) u := by
  have small := h.small
  rw [visit,CrossDeficitRead.atIndex,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
    bind h.cursor,bind h.account,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  unfold delta adjust update
  rw [show ctx+80+16 = ctx+96 by rw [UInt64.add_assoc];rfl]

/-- Local buffer interpretations only. The outcome of the row, decision to
write a market gate, signed debt and amount withheld are conclusions. -/
structure Views (u : SvmState) (ctx ma session r len : Ptr) (i : Nat) (b : Bundle)
    (a : Track) (ls : List Nat) (x : Item) (xs : List Item) : Prop where
  prepared : ∀ v, Frame u v (ctx+112) →
    value v (ctx+112) = pack (net x) →
    Wide.sign (ctx+112) v = .ok (decide (0 < debt x)) v →
    CrossDeficitGate.Inputs v ctx session (pos ma i) r len a ls x xs ∧
    CrossDeficitRetain.Before v ctx session (pos ma i) b x
  gateImages : ∀ v w, Frame u v (ctx+112) → Posted v w ctx session r len b a ls x xs →
    CrossDeficitMark.Terms w (ctx+80) (pos ma i) (dataPtr r)
      (magnitude u (pos ma i)) (price u r) (negative u (pos ma i)) x ∧
    w.readU8 (dataPtr r+213) = flag a x ∧ value w (ctx+80+16) = pack a.withheld

structure Applied (u t : SvmState) (ctx session r len : Ptr) (b : Bundle)
    (a : Track) (ls : List Nat) (x : Item) (xs : List Item) : Prop where
  stages : ∃ v w, Frame u v (ctx+112) ∧ Posted v w ctx session r len b a ls x xs ∧
    Frame w t (ctx+80)
  withheld : value t (ctx+96) = pack (next a x).withheld
  event : traceOf t = traceOf (logged u (events b a x))

theorem result (fetch : Fetch s u ctx ma i r b x) (valid : Current rt slot b rest i x)
    (im : Views u ctx ma session r len i b a ls x xs) :
    if CrossDeficitPlan.ready a x then
      ∃ t, visit ctx ma session (UInt64.ofNat i) s = .ok () t ∧
        Applied u t ctx session r len b a ls x xs
    else ∃ code t, visit ctx ma session (UInt64.ofNat i) s = .err code t ∧ traceOf t = traceOf s := by
  rw [parts fetch]
  obtain ⟨v,fr,check⟩ := CrossDeficitRead.debt fetch.read valid
  by_cases coefficients : CrossDeficitPending.valid x
  · rw [ite_eq_left coefficients] at check
    obtain ⟨one,num,sign⟩ := check
    obtain ⟨data,source⟩ := im.prepared _ fr num sign
    have gate := CrossDeficitGateResult.result data source valid.valid coefficients
    have op : delta u ctx (pos ma i) r u = .ok () v := one
    rw [bind op]
    by_cases good : CrossDeficitPlan.ready a x
    · rw [ite_eq_left good] at gate ⊢
      obtain ⟨w,step,posted⟩ := gate
      obtain ⟨terms,flag,held⟩ := im.gateImages v w fr posted
      obtain ⟨t,done,frame,balance⟩ := CrossDeficitDiscount.result terms flag held
      rw [show ctx+80+16 = ctx+96 by rw [UInt64.add_assoc];rfl] at balance
      have quiet : traceOf v = traceOf (logged u []) := by rw [OwnerTriple.noneLogged,fr.quiet]
      refine ⟨t,?_,⟨v,w,fr,posted,frame⟩,balance,frame.quiet.trans
        (CrossDeficitReport.trans quiet (CrossDeficitGateResult.trace posted))⟩
      rw [bind step]
      exact done
    · rw [ite_eq_right good] at gate ⊢
      obtain ⟨code,t,fail,quiet⟩ := gate
      exact ⟨code,t,refused fail _,quiet.trans (fr.quiet.trans fetch.quiet)⟩
  · rw [ite_eq_right coefficients] at check
    have bad : ¬CrossDeficitPlan.ready a x := fun h => coefficients ⟨h.1,h.2.1⟩
    rw [ite_eq_right bad]
    have op : delta u ctx (pos ma i) r u = .err 6010 v := check
    exact ⟨6010,v,refused op _,fr.quiet.trans fetch.quiet⟩

end Program.CrossDeficitApply
