import FeeOpenCounter

namespace Program.FeeOpenReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (created result attempt commit proposed permitted shard)
open FeeOpenCounter (counter)
open BankWire (message)
open FeeOpenStored (Written)
open FeeOpenBank (Bank)
open FeeOpenRent (settle)
variable {s t : SvmState} {p len : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes}
    {rows : List Row} {env : Governance.Env} {xs : List SerializedAccSpec} {n : UInt8}

/-- A counter cannot be opened again using the output of its own
initialization. This is independent of the later message and payer. -/
theorem once (rt : StartRule.Runtime) (msg next : Bytes) (b d : Row) (n : UInt8)
    (payer market system : Row) :
    commit rt next [payer,market,⟨counter rt msg b d n,UInt64.ofNat (FeeOpenRule.cost rt)⟩,system] =
      none := by
  let dst : Row := ⟨counter rt msg b d n,UInt64.ofNat (FeeOpenRule.cost rt)⟩
  have full : dst.raw.data ≠ [] := by
    simp [dst,counter,created]
  have fail : proposed rt next payer market dst system = none := by
    cases eq : proposed rt next payer market dst system with
    | none => rfl
    | some k => exact (full (FeeOpenPlan.proposedIff.mp eq).2.2.2.1.2.2.1).elim
  change commit rt next [payer,market,dst,system] = none
  simp [commit,attempt,fail]

variable (q : Bank s p len xs env rt rows)
include q

theorem receipt (ok : settle s (accPtr p xs 0) (FeeOpen.entry p s) = some t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧
      commit rt (message s p xs len) rows = some (result rt (message s p xs len) a b d sys n) ∧
      proposed rt (message s p xs len) a b d sys = some n ∧
      permitted rt (message s p xs len) a b ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) rt (message s p xs len) a b n ∧
      FeeOpenBank.Tried s p len xs rows ∧
      let f := counter rt (message s p xs len) b d n
      ActivateShards.Good env b.raw f ∧ byte f 10 = shard (message s p xs len) ∧
      word f 43 = 0 ∧ word f 51 = 0 := by
  cases op : FeeOpen.entry p s with
  | err c st => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨a,b,d,sys,n,rfl,req,write,eq⟩ := FeeOpenRent.settled q op
    obtain ⟨sel,diff,head,_⟩ := FeeOpenPlan.proposedIff.mp req
    obtain ⟨_,_,_,_,_,same,_,permit,_⟩ := FeeOpenSigned.applied q op
    simp only [List.cons.injEq] at same
    obtain ⟨rfl,rfl,rfl,rfl,_⟩ := same
    have contract := (FeeOpenBank.prepared q sel diff head).payment
    rw [op,settle] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨a,b,d,sys,n,rfl,by rw [eq,ite_eq_left yes],req,permit,write,
        (FeeOpenBank.reached q).mpr (Option.isSome_iff_exists.mpr ⟨n,req⟩),
        FeeOpenCounter.good contract.find contract.program req permit⟩
    · contradiction

end Program.FeeOpenReceipt
