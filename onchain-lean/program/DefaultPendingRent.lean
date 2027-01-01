import DefaultPendingSigned

namespace Program.DefaultPendingRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open DefaultPendingBank (Bank)
open DefaultPendingStored (Written)
open BankWire (message)
open CreateBank (funds)
open MarketReservesRule (price)
variable {all out : List Row} {ev : Bytes}

def commit (rt : Runtime) (slot : UInt64) (msg : Bytes) (all : List Row) :
    Option (List Row × Bytes) := do
  let result ← attempt rt slot msg all
  let post ← settle rt all result.1
  return (post,result.2)

def accepted (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  JournalOpenRent.settle s (accPtr p xs 0) (DefaultPending.entry p s)

theorem amount (written : Written s t q rt msg b k) :
    (output rt s.slot b k).g.funds.toNat = funds t q.g ∧
    (output rt s.slot b k).dst.funds.toNat = funds t q.dst ∧
    326 * rt.rate < 2^64 := by
  have debit := written.debit
  have credit := written.credit
  have bound : funds t q.dst < 2^64 := UInt64.toNat_lt _
  refine ⟨?_,?_,?_⟩
  · change (UInt64.ofNat (b.g.funds.toNat - price rt b.dst 198)).toNat = _
    rw [← debit,UInt64.ofNat_toNat]
  · change (UInt64.ofNat (b.dst.funds.toNat + price rt b.dst 198)).toNat = _
    rw [Nat.add_comm,←credit,UInt64.ofNat_toNat]
  · unfold price at credit
    omega

variable (h : Bank s p len xs rt all)
include h

theorem settled (op : DefaultPending.entry p s = .ok () t) :
    ∃ b rest k, all = rows b rest ∧ admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k ∧
      commit rt s.slot (message s p xs len) all =
        if decide (funds t (accPtr p xs 0) = funds s (accPtr p xs 0) ∨
            funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (rows (output rt s.slot b k) rest,event b)
        else none := by
  obtain ⟨b,rest,k,rfl,good,write⟩ := DefaultPendingSigned.applied h op
  have im := DefaultPendingInput.images h.input ((DefaultPendingInput.canonical h.input).mpr good.2.1)
  have prior : funds s (accPtr p xs 0) = b.g.funds.toNat := congrArg UInt64.toNat im.g.balance
  have after : (output rt s.slot b k).g.funds.toNat = funds t (accPtr p xs 0) :=
    (amount write).1
  refine ⟨b,rest,k,rfl,good,write,?_⟩
  have attempted := DefaultPendingPlan.attempted.mpr ⟨k,good,rfl,rfl⟩
  rw [commit,attempted]
  simp only [settle,rows,Bind.bind,Option.bind,guard,← UInt64.toNat_inj,
    UInt64.toNat_zero,after,prior,h.rate,decide_eq_true_eq]
  by_cases ok : funds t (accPtr p xs 0) = b.g.funds.toNat ∨ funds t (accPtr p xs 0) = 0 ∨
      128 * rt.rate ≤ funds t (accPtr p xs 0) <;> simp [ok]
  rfl

theorem complete :
    (∃ t, accepted s p xs = some t) ↔ ∃ out, commit rt s.slot (message s p xs len) all = some out := by
  unfold accepted
  cases op : DefaultPending.entry p s with
  | err c st =>
    have none := (DefaultPendingSigned.refused h).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,JournalOpenRent.settle]
  | ok x t =>
    cases x
    obtain ⟨_,_,_,_,_,_,eq⟩ := settled h op
    rw [eq,JournalOpenRent.settle]
    split <;> simp

theorem rollback : commit rt s.slot (message s p xs len) all = none ↔ accepted s p xs = none := by
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using (not_congr (complete h)).symm

theorem receipt (op : accepted s p xs = some t) :
    ∃ b rest k, all = rows b rest ∧ admitCase rt s.slot (message s p xs len) b rest k ∧
      Written s t (slots p xs len) rt (message s p xs len) b k ∧
      commit rt s.slot (message s p xs len) all =
        some (rows (output rt s.slot b k) rest,event b) := by
  unfold accepted at op
  cases step : DefaultPending.entry p s with
  | err c st => rw [step] at op;contradiction
  | ok x v =>
    cases x
    obtain ⟨b,rest,k,eq,good,write,host⟩ := settled h step
    rw [step,JournalOpenRent.settle] at op
    split at op
    · rename_i pass
      cases op
      rw [ite_eq_left pass] at host
      exact ⟨b,rest,k,eq,good,write,host⟩
    · contradiction

end Program.DefaultPendingRent
