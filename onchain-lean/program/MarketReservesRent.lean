import MarketReservesStored
import JournalOpenRent

namespace Program.MarketReservesRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (rows attempt commit result total)
open MarketReservesInput (bundleRows)
open MarketReservesPlan (Admit attempted)
open MarketReservesSigned (Bank prepared)
open MarketReservesStored (Written)
open JournalOpenRent (settle)
open BankWire (message)
open CreateBank (funds)
variable {input : List Row} {msg : Bytes}

theorem afterDebit : (result rt b k).g.funds.toNat = b.g.funds.toNat - total rt b := by
  have bound := UInt64.toNat_lt b.g.funds
  change (UInt64.ofNat _).toNat = _
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]

theorem returned (req : Admit rt msg b k) :
    commit rt msg (rows b) =
      if (result rt b k).g.funds.toNat = b.g.funds.toNat ∨
          (result rt b k).g.funds.toNat = 0 ∨ 128*rt.rate ≤ (result rt b k).g.funds.toNat then
        some (rows (result rt b k)) else none := by
  rw [commit,attempted.mpr ⟨k,req,rfl⟩]
  change (do
    guard ((result rt b k).g.funds = b.g.funds ∨ (result rt b k).g.funds = 0 ∨
      128 * rt.rate ≤ (result rt b k).g.funds.toNat)
    return rows (result rt b k) : Option (List Row)) = _
  simp only [guard,← UInt64.toNat_inj,UInt64.toNat_zero]
  split <;> rfl

theorem decideRent {paid prior rate f g r : Nat} (debit : f = paid) (balance : g = prior)
    (rent : rate = r) (out : List Row) :
    (if paid = prior ∨ paid = 0 ∨ 128*rate ≤ paid then some out else none) =
    (if decide (f = g ∨ f = 0 ∨ 128*r ≤ f) then some out else none) := by
  simp only [debit,balance,rent,decide_eq_true_eq]

theorem decision {s t : SvmState} {a : Ptr} (req : Admit rt msg b k)
    (debit : funds t a = b.g.funds.toNat - total rt b)
    (prior : funds s a = b.g.funds.toNat) (rate : rt.rate = s.rent.lamportsPerByteYear.toNat) :
    commit rt msg (rows b) =
        if decide (funds t a = funds s a ∨ funds t a = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t a) then
          some (rows (result rt b k)) else none := by
  have exactDebit : funds t a = (result rt b k).g.funds.toNat := debit.trans afterDebit.symm
  exact (returned req).trans (decideRent exactDebit prior rate _)

variable (h : Bank s p len xs rt input)
include h

theorem settled (op : MarketReserves.entry p s = .ok () t) :
    ∃ b k, input = rows b ∧ Admit rt (message s p xs len) b k ∧
      Written s t (slots p xs len) rt b k ∧
      commit rt (message s p xs len) input =
        if decide (funds t (accPtr p xs 0) = funds s (accPtr p xs 0) ∨
            funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (rows (result rt b k)) else none := by
  obtain ⟨b,k,rfl,req,eff⟩ := MarketReservesSigned.applied h op
  have pre : Bank s p len xs rt (bundleRows b []) := h
  have ready := prepared pre req.1 req.2.1 req.2.2.1
  have post := MarketReservesStored.written ready eff
  have cert := decision (s:=s) (t:=t) (a:=(slots p xs len).g) req post.debit
    (MarketReservesService.balance ready) ready.contract.rate
  rw [show (slots p xs len).g = accPtr p xs 0 by rfl] at cert
  exact ⟨b,k,rfl,req,post,cert⟩

theorem accepted : (∃ t, settle s (accPtr p xs 0) (MarketReserves.entry p s) = some t) ↔
    ∃ out, commit rt (message s p xs len) input = some out := by
  cases op : MarketReserves.entry p s with
  | err code st =>
    have none := (MarketReservesSigned.refused h).mpr ⟨code,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨b,k,_,_,_,eq⟩ := settled h op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) input = none ↔
    settle s (accPtr p xs 0) (MarketReserves.entry p s) = none := by
  have none := not_congr (accepted h)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using none.symm

theorem receipt (ok : settle s (accPtr p xs 0) (MarketReserves.entry p s) = some t) :
    ∃ b k, input = rows b ∧
      commit rt (message s p xs len) input = some (rows (result rt b k)) ∧
      Admit rt (message s p xs len) b k ∧ Written s t (slots p xs len) rt b k := by
  cases op : MarketReserves.entry p s with
  | err => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨b,k,rfl,req,post,eq⟩ := settled h op
    rw [op,settle] at ok
    split at ok
    · next yes =>
      cases ok
      exact ⟨b,k,rfl,by rw [eq,ite_eq_left yes],req,post⟩
    · contradiction

end Program.MarketReservesRent
