import PackedVacant

namespace Program.PackedRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled)
open PackedPlan (number proposed permitted result attempt commit)
open BankWire (message)
open PackedStored (Written)
open PackedBank (Bank)
open PackedRequest (shape)
open StartRent (settle)
variable {s t u : SvmState} {x p : Ptr} {a b c d sys : Row} {k : Key} {env : Governance.Env}
    {rt : StartRule.Runtime} {rows tail : List Row} {xs : List SerializedAccSpec} {len : Ptr}
    {out : List Row} {h : Ptr}

variable (q : Bank s p len xs env rt rows)
include q

theorem receipt (ok : settle s (accPtr p xs 0) (PackedStart.run p rt.env.height s) = some t) :
    ∃ a b c d sys tail k, rows = a::b::c::d::sys::tail ∧
      commit rt (message s p xs len) rows =
        some (result rt (message s p xs len) a b c d sys tail k) ∧
      proposed rt (message s p xs len) a b c d sys = some k ∧
      permitted rt (message s p xs len) a b c ∧
      reconciled rt b.raw c.raw (number (message s p xs len)) tail = true ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
        rt (message s p xs len) a b c k ∧
      PackedVacant.Book c.raw (PackedVacant.page rt a b c d (message s p xs len) k) tail ∧
      PackedBank.Tried s p len xs rows := by
  cases op : PackedStart.run p rt.env.height s with
  | err code st => rw [op] at ok;contradiction
  | ok x u =>
    cases x
    obtain ⟨a,b,c,d,sys,tail,k,rfl,req,permit,book,write,eq⟩ := PackedRent.settled q op
    rw [op,settle] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨a,b,c,d,sys,tail,k,rfl,by rw [eq,ite_eq_left yes],req,permit,book,write,
        PackedVacant.preserved book,
        (PackedBank.reached q).mpr (Option.isSome_iff_exists.mpr ⟨k,req⟩)⟩
    · contradiction

theorem topLevel (nested : rt.env.height ≠ 1) :
    (∃ code st, PackedStart.run p rt.env.height s = .err code st ∧
      OwnerReceipt.visible s (PackedStart.run p rt.env.height s) = s) ∧
    settle s (accPtr p xs 0) (PackedStart.run p rt.env.height s) = none := by
  have none : attempt rt (message s p xs len) rows = none := by
    cases op : attempt rt (message s p xs len) rows with
    | none => rfl
    | some out =>
      obtain ⟨_,_,_,_,_,_,_,_,_,h,_⟩ := shape op
      exact (nested (PackedGrant.priceAndChecks.mp h).2.2.1).elim
  exact ⟨(PackedSigned.refused q).mp none,(PackedRent.rollback q).mp (by simp [commit,none])⟩

end Program.PackedRights
