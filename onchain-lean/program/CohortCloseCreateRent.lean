import CohortCloseCreatePair

namespace Program.CohortCloseCreateRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CohortCloseCreateRule
open MarketReservesRule (price)
open MarketReservesPay (Valid)
open MarketReservesAccount (credit)
open CreateBank (funds)
variable {s t u : SvmState} {rt : StartRule.Runtime}
variable {q : Slots} {b : Roles} {msg : Bytes} {rb gb : UInt8}

/-- Both accounts use the initial rent schedule. Overfunding is retained
at its own address. Only the two shortfalls can be charged to the payer. -/
theorem minimum (rt : StartRule.Runtime) (row : OrderRule.Row) (space : Nat) :
    credit rt row space = max row.funds.toNat ((space+128)*rt.rate) := by
  unfold credit price
  omega

structure Balanced (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Roles) : Prop where
  receipt : funds t q.receipt = max b.receipt.funds.toNat (498*rt.rate)
  progress : funds t q.progress = max b.progress.funds.toNat (231*rt.rate)
  debit : funds t q.payer + total rt b = funds s q.payer
  conserved : funds t q.payer + funds t q.receipt + funds t q.progress =
    funds s q.payer + b.receipt.funds.toNat + b.progress.funds.toNat

theorem balanced (before : funds s q.payer = b.payer.funds.toNat)
    (ok : Permit rt msg b rb gb) (post : Written s t q rt b rb gb) :
    Balanced s t q rt b := by
  have r := post.receipt.balance
  have p := post.progress.balance
  have enough := ok.2.2.2.2
  have debit := post.debit
  refine ⟨r.trans (minimum ..),p.trans (minimum ..),by omega,?_⟩
  unfold credit at r p
  unfold total at enough debit
  omega

/-- The final payer test belongs after the remaining settlement checks.
The decision here remains applicable whenever the continuation leaves
payer lamports unchanged. -/
theorem finalRent (before : funds s q.payer = b.payer.funds.toNat)
    (post : Written s t q rt b rb gb) (same : funds u q.payer = funds t q.payer)
    (rate : rt.rate = s.rent.lamportsPerByteYear.toNat) :
    let left := b.payer.funds.toNat - total rt b
    (funds u q.payer = funds s q.payer ∨ funds u q.payer = 0 ∨
      128*s.rent.lamportsPerByteYear.toNat ≤ funds u q.payer) ↔
      (left = b.payer.funds.toNat ∨ left = 0 ∨ 128*rt.rate ≤ left) := by
  rw [same,post.debit,before,← rate]

theorem created (bank : Bank s q rt msg b) (lay : Layout q) (ok : Valid b.payer b.sys)
    (op : issue q s = .ok () t) : Balanced s t q rt b := by
  obtain ⟨_,_,permit,post⟩ := CohortCloseCreatePair.accepted bank lay ok op
  exact balanced bank.balance permit post

end Program.CohortCloseCreateRent
