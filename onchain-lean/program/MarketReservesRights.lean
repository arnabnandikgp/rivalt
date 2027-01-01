import MarketReservesRent
import MarketReservesEmpty
import MarketReservesLink

namespace Program.MarketReservesRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (rows result total price created attempt commit)
open MarketReservesPlan (Admit)
open MarketReservesStored (Written)
open MarketReservesSigned (Bank)
open MarketReservesEmpty (Empty)
open MarketReservesLink (Consistent journal)
open MarketReservesAccount (credit)
open CreateBank (funds)
open BankWire (message)
open JournalOpenRent (settle)
variable {input : List Row} {msg : Bytes} {r : Row} {n : Nat}

theorem maxCredit (rt : StartRule.Runtime) (r : Row) (n : Nat) :
    credit rt r n = max ((n+128)*rt.rate) r.funds.toNat := by
  unfold credit price
  omega

theorem destination (eq : funds t p = credit rt r n) (id : Key) (image : Bytes) :
    (created rt r id n image).funds.toNat = funds t p := by
  change (UInt64.ofNat (r.funds.toNat + price rt r n)).toNat = _
  rw [Nat.add_comm,←show funds t p = price rt r n + r.funds.toNat from eq,UInt64.ofNat_toNat]

structure Matches (t : SvmState) (q : Slots) (o : Bundle) : Prop where
  payer : o.g.funds.toNat = funds t q.g
  vault : o.vault.funds.toNat = funds t q.vault
  ins : o.ins.funds.toNat = funds t q.ins
  fees : o.fees.funds.toNat = funds t q.fees
  pool : o.pool.funds.toNat = funds t q.pool

theorem exactBalances (h : Written s t q rt b k) : Matches t q (result rt b k) :=
  ⟨MarketReservesRent.afterDebit.trans h.debit.symm,destination h.records.vault.balance _ _,
    destination h.records.ins.balance _ _,destination h.records.fees.balance _ _,
    destination h.records.pool.balance _ _⟩

def lamports (o : Bundle) :=
  o.g.funds.toNat + o.vault.funds.toNat + o.ins.funds.toNat + o.fees.funds.toNat + o.pool.funds.toNat

theorem conservation (req : Admit rt msg b k) (h : Written s t q rt b k) :
    lamports (result rt b k) = lamports b := by
  have ok := req.2.2.2.1.2.2.2.2
  obtain ⟨payer,v,i,f,p⟩ := exactBalances h
  rw [lamports,payer,v,i,f,p,h.debit,h.records.vault.balance,h.records.ins.balance,
    h.records.fees.balance,h.records.pool.balance,lamports]
  unfold total at *
  unfold credit
  omega

/-- A new payer balance or later rent schedule cannot make an existing
classic token vault into a vacant destination. -/
theorem once (o : Bundle) (after : StartRule.Runtime) (k : Bumps) (g : Row)
    (next : Bytes) (rt : StartRule.Runtime) :
    attempt rt next (rows {(result after o k) with g := g}) = none := by
  let image := {(result after o k) with g := g}
  change attempt rt next (rows image) = none
  cases eq : attempt rt next (rows image) with
  | none => rfl
  | some out =>
    obtain ⟨_,req,_⟩ := MarketReservesPlan.attempted.mp eq
    have owner : CreateDomainToken.classic = 0 := req.2.2.2.1.1.2.1
    exact (by decide : CreateDomainToken.classic ≠ 0) owner |>.elim

theorem receipt (h : Bank s p len xs rt input)
    (ok : settle s (accPtr p xs 0) (MarketReserves.entry p s) = some t) :
    ∃ b k, input = rows b ∧
      commit rt (message s p xs len) input = some (rows (result rt b k)) ∧
      Admit rt (message s p xs len) b k ∧ Written s t (slots p xs len) rt b k ∧
      Empty (result rt b k) ∧ Matches t (slots p xs len) (result rt b k) ∧
      lamports (result rt b k) = lamports b ∧
      (Consistent rt b → ∀ dst, JournalOpenRights.Reserve rt (journal (result rt b k) dst)
        b.vault.raw.account.key b.mint.raw.account.key b.auth.raw.account.key) := by
  obtain ⟨b,k,eq,accepted,req,post⟩ := MarketReservesRent.receipt h ok
  exact ⟨b,k,eq,accepted,req,post,MarketReservesEmpty.empty req.2.1 req.2.2.1 k,
    exactBalances post,conservation req post,
    MarketReservesLink.reserve req.2.2.2.2.1 req.2.2.2.2.2⟩

end Program.MarketReservesRights
