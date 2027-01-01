import FeeOpenCounter
import PrefundFeeRent

namespace Program.PrefundFeeReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (created shard seeds)
open PrefundFeeRule (result attempt commit proposed permitted)
open FeeOpenCounter (counter layout field)
open BankWire (message)
open PrefundFeeStored (Written)
open PrefundFeeBank (Bank)
open PrefundFeeRent (settle)
variable {s t : SvmState} {p len : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes}
    {rows : List Row} {env : Governance.Env} {xs : List SerializedAccSpec} {n : UInt8}

/-- A counter cannot be opened again using the output of its own
initialization. This is independent of the later message and payer. -/
theorem once (rt : StartRule.Runtime) (msg next : Bytes) (b d : Row) (n : UInt8)
    (payer market system : Row) (prior : Ptr) :
    commit rt next [payer,market,⟨counter rt msg b d n,prior⟩,system] = none := by
  let dst : Row := ⟨counter rt msg b d n,prior⟩
  have full : dst.raw.data ≠ [] := by
    simp [dst,counter,created]
  have fail : attempt rt next [payer,market,dst,system] = none := by
    cases eq : attempt rt next [payer,market,dst,system] with
    | none => rfl
    | some out =>
      obtain ⟨_,_,ok,_⟩ := PrefundFeePlan.requested.mp eq
      exact (full ok.1.2.1).elim
  change commit rt next [payer,market,dst,system] = none
  simp [commit,fail]

/-- A successful preparation creates an acceptable activation witness
for exactly the signed shard. Both pending fields are empty. -/
theorem good (find : rt.find = env.derive) (id : env.runtime.clearing = rt.env.program)
    (req : proposed rt msg a b d sys = some n) (ok : permitted rt msg a b d) :
    let f := counter rt msg b d n
    ActivateShards.Good env b.raw f ∧ byte f 10 = shard msg ∧
    word f 43 = 0 ∧ word f 51 = 0 := by
  obtain ⟨sel,_,_,_,derived⟩ := PrefundFeePlan.proposedIff.mp req
  obtain ⟨size,tag,ver,bump,number,market,total,fills⟩ := layout sel b d n rt
  let f := counter rt msg b d n
  have small : (byte f 10).toNat < 4 := by
    rw [number]
    exact UInt8.lt_iff_toNat_lt.mp ok.2.2.2.2
  refine ⟨(ActivateCounter.valid ..).mpr ⟨⟨⟨id.symm,ok.1.2.2,size,tag,ver⟩,
    small,?_,market⟩,?_⟩,number,total,fills⟩
  · rw [total,fills];rfl
  · rw [ActivateCounterKey.seeds,number,bump,← find]
    rw [seeds,field sel] at derived
    exact derived

variable (q : Bank s p len xs env rt rows)
include q

theorem receipt (ok : settle s (accPtr p xs 0) (PrefundFee.entry p s) = some t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧
      commit rt (message s p xs len) rows = some (result rt (message s p xs len) a b d sys n) ∧
      proposed rt (message s p xs len) a b d sys = some n ∧
      permitted rt (message s p xs len) a b d ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) rt (message s p xs len) a b d n ∧
      PrefundFeeBank.Tried s p len xs rows ∧
      let f := counter rt (message s p xs len) b d n
      ActivateShards.Good env b.raw f ∧ byte f 10 = shard (message s p xs len) ∧
      word f 43 = 0 ∧ word f 51 = 0 := by
  cases op : PrefundFee.entry p s with
  | err c st => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨a,b,d,sys,n,rfl,req,write,eq⟩ := PrefundFeeRent.settled q op
    obtain ⟨sel,diff,head,_⟩ := PrefundFeePlan.proposedIff.mp req
    obtain ⟨_,_,_,_,_,same,_,permit,_⟩ := PrefundFeeSigned.applied q op
    simp only [List.cons.injEq] at same
    obtain ⟨rfl,rfl,rfl,rfl,_⟩ := same
    have contract := (PrefundFeeBank.prepared q sel diff head).payment
    rw [op,settle] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨a,b,d,sys,n,rfl,by rw [eq,ite_eq_left yes],req,permit,write,
        (PrefundFeeBank.reached q).mpr (Option.isSome_iff_exists.mpr ⟨n,req⟩),
        good contract.find contract.program req permit⟩
    · contradiction

end Program.PrefundFeeReceipt
