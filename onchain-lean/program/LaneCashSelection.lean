import LaneCashPlan

namespace Program.LaneCashSelection
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}

theorem decision : plan e a xs t = some p ↔
    (t.into = true ∧ ∃ y, LaneCashMove.deposit (money a) t.amount = some y ∧ topUp a y = p) ∨
    (t.into = false ∧ ∃ x ks y pair,
      snapshot e a xs = some (x,ks) ∧
      LaneCashMove.release (money a) t.amount x (policy a) = some y ∧
      pay e a xs (due x).toNat = some pair ∧ out a x y pair ks = p) := by
  cases dir : t.into <;> simp [plan,dir,Option.bind_eq_some_iff,Prod.exists]

theorem quote {x : Row} {ks : List Key} (snap : snapshot e a xs = some (x,ks)) :
    x.market = UInt32.ofNat (decode (market a)) ∧ x.leg = leg a.position ∧
    ∃ st ∈ xs, ∃ risk ∈ xs,
      ks = [st.account.key,risk.account.key] ∧ key risk 11 = a.domain.account.key ∧
      key st 10 = key risk 43 ∧ word risk 169 = word st 42 ∧
      RiskWire.live e.clock (read risk.data 119 8) (RiskWire.signed risk.data 127 8)
        (RiskWire.signed risk.data 205 8) ∧
      x.price = RiskWire.signed risk.data 135 16 * Portfolio.quantum ∧
      x.index = RiskWire.signed risk.data 181 16 := by
  simp [snapshot,Option.bind_eq_some_iff,Prod.exists] at snap
  obtain ⟨mk,_,s,_,r,_,_,h,rfl,rfl⟩ := snap
  obtain ⟨mid,l,st,hs,risk,hr,sk,rk,marketKey,domain,linked,_,rev,live,price,index⟩ :=
    RiskWire.loaded h
  exact ⟨mid,l,st,hs,risk,hr,by rw [sk,rk],domain,marketKey.trans linked.symm,
    rev,live,price,index⟩

theorem zero : pay e a xs 0 = some none := by simp [pay]

theorem debt {d : Nat} {pair : Option AccountsPaid} (pos : 0 < d) :
    pay e a xs d = some pair ↔ ∃ l pool y, load e a xs = some (l,pool) ∧
      LaneCashBacking.credit (funds l pool) d (money a).fraction = some y ∧
      some (AccountsPaid.mk l pool y) = pair := by
  simp [pay,Nat.ne_of_gt pos,Option.bind_eq_some_iff,Prod.exists]

end Program.LaneCashSelection
