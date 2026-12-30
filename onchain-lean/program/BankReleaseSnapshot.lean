import BankReleaseAt

namespace Program.BankReleaseSnapshot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {loc : Venue.Tick.Location} {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

open BankReleasePrior
open BankReleaseAfter

open BankReleasePrevious
open BankReleaseRun (units)
open BankReleaseOff (Funded Payment)

open BankReleaseAt
open ReleaseRequest (Book Resolved)
variable {acc : Ptr} {y' : SvmState}

def request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) : Book :=
  let a := rows s p xs
  ⟨e,a.owner,a.domain,a.margin,a.pos,a.risk,a.exec,a.ledger,witnesses s p xs,addr,v⟩

structure Derivation (e : Governance.Env) (a : Accounts) (addr : RiskWire.Keys) : Prop where
  market : ∃ k, e.derive [Creation.seed "market",field a.pos 53 4] = some (addr.market,k)
  state : ∃ k, e.derive [Creation.seed "mstate",field a.pos 53 4] = some (addr.state,k)
  risk : ∃ k, e.derive [Creation.seed "risk_snap",field a.domain 10 2,field a.pos 53 4] =
    some (addr.risk,k)
  settlement : ∃ k, e.derive [Creation.seed "settle",field a.pos 53 4,Creation.zeros 2] =
    some (addr.settlement,k)

theorem accounts (lo : 7 ≤ xs.length) :
    (request s p xs e addr v).accounts = records s p xs := by
  rw [BankReleaseWitness.full lo]
  rfl

theorem resolved (ready : Ready s p xs len e keys)
    (load : BankReleaseRow.Loaded s p xs e addr v) (ok : Allowed (rows s p xs) v)
    (derived : Derivation e (rows s p xs) addr) :
    Resolved (request s p xs e addr v) := by
  have high := ready.1.2
  refine ⟨ready.2.2.2.2.1,?_,derived.market,derived.state,derived.risk,derived.settlement,
    load.1,ok.1.1,ok.1.2⟩
  change (witnesses s p xs).length ≤ 64
  rw [BankReleaseWitness.length];omega

theorem input (h : BankReleasePrevious.Service s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v) :
    ReleaseNext.Input z (layout p xs len) ctx (stride (rows s p xs)) (request s p xs e addr v) := by
  obtain ⟨_,data,bytes,width⟩ := atPayment h ready pass
  have recSize := (BankReleaseMember.checked h.toMarket ready pass.prep h.roomMember (h.width ready)).recSize
  exact ⟨data,bytes,recSize,width⟩

def Before (s t : SvmState) (ctx : Ptr) :=
  t.stackSp.toNat ≤ s.stackSp.toNat ∧ CollectSearch.Stable s t ∧
  ∀ j : Ptr, ctx.toNat ≤ j.toNat → j.toNat < ctx.toNat+160 → t.mem j = s.mem j

theorem carry (v : CollectView.View s ctx tail visits) (f : Before s t ctx) :
    CollectView.View t ctx tail visits ∧ t.readU64 ctx = s.readU64 ctx := by
  have lo := v.lo
  have top := v.hi
  have dep := f.1
  have word (j : Ptr) (le : j.toNat ≤ 152) :
      t.readU64 (ctx+j) = s.readU64 (ctx+j) := by
    have off : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun l a b => f.2.2 l (by omega) (by omega))
  have pid := word 0 (by decide)
  rw [UInt64.add_zero] at pid
  refine ⟨⟨by omega,v.hi,?_,?_,v.cap,v.distinct,?_,v.known⟩,pid⟩
  · rw [word 152 (by decide)];exact CollectTable.unchanged f.2.1 v.tab
  · rw [word 24 (by decide)];exact v.size
  · rw [word 32 (by decide)];exact v.tracked

theorem pointer (hi : ctx.toNat+432 ≤ 0x400000000) (i : Ptr)
    (lo : 160 ≤ i.toNat) (endAt : i.toNat ≤ 424) (val : Ptr) :
    Before s (s.writeU64 (ctx+i) val) ctx := by
  have pos : (ctx+i).toNat = ctx.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
  refine ⟨Nat.le_refl _,?_,?_⟩
  · intro j ge
    change 0x400000000 ≤ j.toNat at ge
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  · intro j ge lt
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

end Program.BankReleaseSnapshot
