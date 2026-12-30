import BankReleaseReadback

namespace Program.BankReleaseConservation
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseWitness
open BankReleaseSigned (Service Receipt)
open Portfolio (due)
open scoped Classical
variable {left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut raw : Raw}

variable {a : Accounts}

open BankReleaseDebit (funds)
open BankReleaseSnapshot (request)
open BankReleaseRecord (eight)
open BankReleaseReadback (front)
variable {a' : Accounts} {vault n : Ptr} {debit : Nat}

/-- Additional funded allocations may belong to unrelated users.
Reclassification must leave the amount beyond both cash balances
unchanged, for every external vault balance backing the input. -/
def slack (a : Accounts) : Int :=
  ((word a.ledger 44).toNat : Int) - (word a.pos 45).toNat - (word a.margin 83).toNat

def allocated (a : Accounts) : Nat :=
  (word a.ledger 44).toNat + (word a.ledger 52).toNat + (word a.ledger 60).toNat

structure Conserved (a b : Accounts) : Prop where
  spare : slack b = slack a
  all : allocated b = allocated a
  backing : ∀ vault, Custody.backed (funds a vault) = true → Custody.backed (funds b vault) = true

theorem preserve (cash : (word a'.pos 45).toNat + debit ≤ (word a.pos 45).toNat)
    (total : (word a'.pos 45).toNat + (word a'.margin 83).toNat + debit =
      (word a.pos 45).toNat + (word a.margin 83).toNat)
    (active : (word a'.ledger 44).toNat + debit = (word a.ledger 44).toNat)
    (paid : (word a'.ledger 60).toNat = (word a.ledger 60).toNat + debit)
    (fees : (word a'.ledger 52).toNat = (word a.ledger 52).toNat) : Conserved a a' := by
  refine ⟨by unfold slack;omega,by unfold allocated;omega,?_⟩
  intro vault init
  rw [Custody.backed_iff] at init ⊢
  simp only [funds,Custody.project,Rivalt.Cash.ready] at init ⊢
  omega

theorem position (sz : raw.data.length = 157) (v : Portfolio.Row) (left : Ptr) :
    word (ReleaseFlowResult.position raw v left) 45 = left := by
  have size := ReleaseSlot.size sz v
  unfold word ReleaseFlowResult.position
  simp only [← ReleaseSlot.host sz,ReleasePayStore.position,
    read_write64 (ReleaseSlot.settledPosition raw v).data 45 left (by omega),UInt64.ofNat_toNat]

theorem parent (sz : raw.data.length = 1698) (right rev : Ptr) :
    word (ReleasePayStore.parent raw right rev) 83 = right := by
  have fit : 83+8 ≤ raw.data.length := by omega
  have first := length64 raw.data 83 right fit
  have next : 101+8 ≤ (write64 raw.data 83 right).length := by omega
  simp only [ReleasePayStore.parent,word,disjoint64 _ _ _ next 83 8 (.inl (by decide)),
    read_write64 _ _ _ fit,UInt64.ofNat_toNat]

theorem balances (bal : ReleaseReceipt.balances (request s p xs e addr v) n left right cashOut)
    (ps : (rows s p xs).pos.data.length = 157) (ms : (rows s p xs).margin.data.length = 1698)
    (ls : (rows s p xs).ledger.data.length = 76) (width : cashOut.data.length = 76)
    (pos : a'.pos = ReleaseFlowResult.position (rows s p xs).pos v left)
    (gain : a'.margin = ReleasePayStore.parent (rows s p xs).margin right rev)
    (ledger : a'.ledger = cashOut) :
    Conserved (rows s p xs) a' := by
  simp only [ReleaseReceipt.balances,BankReleaseSnapshot.request] at bal
  obtain ⟨_,_,income,equity,cost,dust,_,_,active,paid,fees,_⟩ := bal
  have pool : 0 ≤ (ReleasePayment.credit v).pool := Int.le_max_left _ _
  have nonneg : 0 ≤ (ReleasePayment.credit v).atoms := by unfold Portfolio.unit at cost;omega
  apply preserve (debit := (ReleasePayment.credit v).atoms.toNat)
  · rw [pos,position ps]
    omega
  · rw [pos,position ps,gain,parent ms]
    omega
  · rw [ledger,(eight _ 44 (by omega)).2,(eight _ 44 (by omega)).2]
    exact active
  · rw [ledger,(eight _ 60 (by omega)).2,(eight _ 60 (by omega)).2]
    exact paid
  · rw [ledger,(eight _ 52 (by omega)).2,(eight _ 52 (by omega)).2]
    exact fees


variable (h : Service s p xs len e keys addr)
    (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut)
include h eff

theorem conserved : Conserved (rows s p xs) (rows post p xs) := by
  have ready := eff.admitted.1
  have sh := ready.2.2.2.1
  have im := BankReleaseTable.images h.wire h.id ready.1.1 sh (h.passive sh)
  have width := (BankReleaseReadback.cashSize im.ls eff.decision.2.2.2.2.1).1.trans im.ls
  have data := front h eff
  simp only [headRows,List.cons.injEq] at data
  exact balances eff.balances im.ps im.ms im.ls width data.2.2.2.1 data.2.2.1 data.2.2.2.2.2.2.1

end Program.BankReleaseConservation
