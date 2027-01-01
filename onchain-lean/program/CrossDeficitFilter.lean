import CrossDeficitVisible
import CrossDeficitChange

namespace Program.CrossDeficitFilter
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
open CrossDeficitPlan (Track fresh first next addMarket)
variable {acc : Track} {ls : List Nat} {space : Nat}
open CrossDeficitVisible (View)
open CrossDeficitInsert (Table)
open CrossDeficitHold (hold gate insert)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx session a r : Ptr}

def commit (ctx session a r : Ptr) (id : UInt32) : SolanaM Unit := do
  let count ← loadU64 ctx 144
  SolanaM.require (count < 16) 6042
  storeU64 ctx 144 (count+1)
  if 103+4*(count+1) <= (← AccountView.dataLen session) then
    CrossDeficitHold.insert (dataPtr session+99) id
  Wide.negate (ctx+112) (ctx+112)
  gate (dataPtr session) a (ctx+112) (dataPtr r)

def restrict (ctx session a r : Ptr) (id : UInt32) : SolanaM Unit := do
  requireWritable r 6028
  CrossDeficitPolicy.change (dataPtr r)
  commit ctx session a r id

theorem chosen (h : View space acc ls (x::xs))
    (sign : Wide.sign (ctx+112) s = .ok (decide (0 < debt x)) s)
    (market : s.readU32 a = x.leg.market)
    (table : Table s (dataPtr session+99) ls) :
    hold ctx session a r s =
      if fresh acc x then restrict ctx session a r x.leg.market s else .ok () s := by
  have member := h.prior x (by simp)
  have result := CrossDeficitTable.membership table h.cap x.leg.market
  change _ = SvmStep.ok (if mid x ∈ ls then (1:Ptr) else 0) s at result
  rw [hold,bind sign]
  by_cases loss : 0 < debt x
  · rw [decide_eq_true loss]
    simp only [Bool.not_true,Bool.false_eq_true,ite_false]
    rw [bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..),UInt64.add_zero,
      UInt64.add_zero,market,bind result]
    by_cases known : mid x ∈ ls
    · have no : ¬ fresh acc x := fun e => e.2 (member.mp known)
      rw [ite_eq_left known,ite_eq_right no]
      rfl
    · have add : fresh acc x := ⟨loss,mt member.mpr known⟩
      rw [ite_eq_right known,ite_eq_left add]
      rfl
  · have no : ¬ fresh acc x := fun e => loss e.1
    rw [decide_eq_false loss,ite_eq_right no]
    rfl

theorem changed (writable : s.readU8 (r+ABI.accIsWritableOffset) ≠ 0 ↔
      x.risk.raw.account.writable = true)
    (im : BytesAt s (dataPtr r) x.risk.raw.data) (len : x.risk.raw.data.length = 243)
    (session a ctx : Ptr) :
    restrict ctx session a r x.leg.market s = .ok () t ↔
      CrossDeficitPlan.changeable x ∧
      ∃ u, CrossDeficitPolicy.change (dataPtr r) s = .ok () u ∧
        FundChunk.Chunk s u (dataPtr r) 243 (CrossDeficitPlan.changed x.risk.raw) ∧
        commit ctx session a r x.leg.market u = .ok () t := by
  have eff := CrossDeficitChange.effect im len
  rw [restrict,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [requireWritable_ok_iff,writable,and_assoc,exists_and_left,exists_eq_left]
  rw [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨w,u,op,tail⟩
    exact ⟨⟨w,eff.1.mp ⟨_,op⟩⟩,u,op,eff.2 _ op,tail⟩
  · rintro ⟨allowed,u,op,_,tail⟩
    exact ⟨allowed.1,u,op,tail⟩

end Program.CrossDeficitFilter
