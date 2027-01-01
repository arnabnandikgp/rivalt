import BackstopRegisterSigned
import JournalOpenRent

namespace Program.BackstopRegisterRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterStored (Written)
open BackstopRegisterWire (body route)
open BackstopRegisterBody (Service Linked)
open BackstopRegisterPlan (Found requested)
open BankWire (message)
open GovernProof (Success)
open BackstopRegisterSigned (Bank Admit prepared)
open JournalOpenRent (settle)
open CreateBank (funds)

theorem afterDebit : (result rt msg f k).o.funds.toNat = f.o.funds.toNat - total rt f := by
  have bound := UInt64.toNat_lt f.o.funds
  change (UInt64.ofNat _).toNat = _
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]

theorem returned (s : SvmState) (req : Admit rt msg f k) :
    commit rt s.slot msg (Fixed.list f []) =
      if (result rt msg f k).o.funds.toNat = f.o.funds.toNat ∨
          (result rt msg f k).o.funds.toNat = 0 ∨ 128*rt.rate ≤ (result rt msg f k).o.funds.toNat then
        some ((result rt msg f k).list []) else none := by
  rw [commit,requested.mpr ⟨req.1,k,req.2,rfl,rfl⟩]
  change (do
    guard ((result rt msg f k).o.funds = f.o.funds ∨ (result rt msg f k).o.funds = 0 ∨
      128 * rt.rate ≤ (result rt msg f k).o.funds.toNat)
    return (result rt msg f k).list [] : Option (List Row)) = _
  simp only [guard,← UInt64.toNat_inj,UInt64.toNat_zero]
  split <;> rfl

theorem decideRent {paid prior rate f g r : Nat} (debit : f = paid) (balance : g = prior)
    (rent : rate = r) (out : List Row) :
    (if paid = prior ∨ paid = 0 ∨ 128*rate ≤ paid then some out else none) =
    (if decide (f = g ∨ f = 0 ∨ 128*r ≤ f) then some out else none) := by
  simp only [debit,balance,rent,decide_eq_true_eq]

theorem decision {s t : SvmState} {a : Ptr} (req : Admit rt msg f k)
    (debit : funds t a = f.o.funds.toNat - total rt f)
    (prior : funds s a = f.o.funds.toNat) (rate : rt.rate = s.rent.lamportsPerByteYear.toNat) :
    commit rt s.slot msg (Fixed.list f []) =
        if decide (funds t a = funds s a ∨ funds t a = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t a) then
          some ((result rt msg f k).list []) else none := by
  have exactDebit : funds t a = (result rt msg f k).o.funds.toNat := debit.trans afterDebit.symm
  exact (returned s req).trans (decideRent exactDebit prior rate _)

variable (h : Bank s p len xs rt rows)
include h

theorem settled (op : BackstopRegister.entry p s = .ok () t) :
    ∃ f k, rows = Fixed.list f [] ∧ Admit rt (message s p xs len) f k ∧
      Written s t (slots p len xs) rt (message s p xs len) f k ∧
      commit rt s.slot (message s p xs len) rows =
        if decide (funds t (accPtr p xs 1) = funds s (accPtr p xs 1) ∨
            funds t (accPtr p xs 1) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 1)) then
          some ((result rt (message s p xs len) f k).list []) else none := by
  obtain ⟨f,k,rfl,req,eff⟩ := BackstopRegisterSigned.applied h op
  have pre : Bank s p len xs rt (Fixed.list f []) := h
  have ready := prepared pre req.1.1 req.1.2.1 req.1.2.2.1
  have post := eff
  have cert := decision (s:=s) (t:=t) (a:=(slots p len xs).o) req post.owner
    post.initial ready.svc.rate
  rw [show (slots p len xs).o = accPtr p xs 1 by rfl] at cert
  exact ⟨f,k,rfl,req,post,cert⟩

theorem accepted : (∃ t, settle s (accPtr p xs 1) (BackstopRegister.entry p s) = some t) ↔
    ∃ out, commit rt s.slot (message s p xs len) rows = some out := by
  cases op : BackstopRegister.entry p s with
  | err code st =>
    have none := (BackstopRegisterSigned.refused h).mpr ⟨code,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨f,k,_,_,_,eq⟩ := settled h op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt s.slot (message s p xs len) rows = none ↔
    settle s (accPtr p xs 1) (BackstopRegister.entry p s) = none := by
  have none := not_congr (accepted h)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using none.symm

theorem receipt (ok : settle s (accPtr p xs 1) (BackstopRegister.entry p s) = some t) :
    ∃ f k, rows = Fixed.list f [] ∧
      commit rt s.slot (message s p xs len) rows = some ((result rt (message s p xs len) f k).list []) ∧
      Admit rt (message s p xs len) f k ∧ Written s t (slots p len xs) rt (message s p xs len) f k := by
  cases op : BackstopRegister.entry p s with
  | err => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨f,k,rfl,req,post,eq⟩ := settled h op
    rw [op,settle] at ok
    split at ok
    · next yes =>
      cases ok
      exact ⟨f,k,rfl,by rw [eq,ite_eq_left yes],req,post⟩
    · contradiction

end Program.BackstopRegisterRent
