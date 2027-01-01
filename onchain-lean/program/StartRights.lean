import StartRent

namespace Program.StartRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (selected created result attempt commit proposed permitted)
open AccountView (dataPtr)
open BankWire (message)
open StartStored (Written)
open StartBank (Bank)
open StartRent (settle)
variable {s t u : SvmState} {x y p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes}
    {rows : List Row} {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec}
    {out : List Row}

/-- A vacant order has only a margin and a user-selected identifier.
Every byte from the financial key through the status and padding is zero.
Placement is responsible for choosing a position generation. -/
def Vacant (s : SvmState) (y : Ptr) (b : Row) (msg : Bytes) (n : UInt8) : Prop :=
  BytesAt s (dataPtr y) (created b.raw msg n) ∧
    (created b.raw msg n).drop 50 = List.replicate 340 0

variable (q : Bank s p len xs env rt rows)
include q

theorem receipt (ok : settle s (accPtr p xs 0) (OrderStart.run p rt.env.height s) = some t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧
      commit rt (message s p xs len) rows = some (result rt (message s p xs len) a b d sys n) ∧
      proposed rt (message s p xs len) a b d sys = some n ∧ permitted rt a b ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) rt (message s p xs len) a b n ∧
      Vacant t (accPtr p xs 2) b (message s p xs len) n ∧
      StartBank.Tried s p len xs rows := by
  cases op : OrderStart.run p rt.env.height s with
  | err c st => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨a,b,d,sys,n,rfl,req,write,eq⟩ := StartRent.settled q op
    obtain ⟨sel,_⟩ := StartPlan.proposedIff.mp req
    obtain ⟨_,_,_,_,_,same,_,permit,_⟩ := StartSigned.applied q op
    simp only [List.cons.injEq] at same
    obtain ⟨rfl,rfl,rfl,rfl,_⟩ := same
    rw [op,settle] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨a,b,d,sys,n,rfl,by rw [eq,ite_eq_left yes],req,permit,write,
        ⟨write.payload,StartStored.vacant sel n b⟩,
        (StartBank.reached q).mpr (Option.isSome_iff_exists.mpr ⟨n,req⟩)⟩
    · contradiction

theorem topLevel (nested : rt.env.height ≠ 1) :
    (∃ code st, OrderStart.run p rt.env.height s = .err code st ∧
      OwnerReceipt.visible s (OrderStart.run p rt.env.height s) = s) ∧
    settle s (accPtr p xs 0) (OrderStart.run p rt.env.height s) = none := by
  have none : attempt rt (message s p xs len) rows = none := by
    cases op : attempt rt (message s p xs len) rows with
    | none => rfl
    | some out =>
      obtain ⟨_,_,_,_,_,_,_,h,_⟩ := StartBank.shape op
      exact (nested h.2.2.2.1).elim
  exact ⟨(StartSigned.refused q).mp none,(StartRent.rollback q).mp (by simp [commit,none])⟩

end Program.StartRights
