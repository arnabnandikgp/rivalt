import MakerInitDecision

namespace Program.MakerInitFrame
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

open MakerInitDecision (Effect request Allows)
variable (out : Effect s u post p xs len bb pb)

structure Stable (s t u post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  bookHeader : BankFrame.same t post (dstB p xs) 88
  priceHeader : BankFrame.same u post (dstP p xs) 88
  ownerFunds : funds post (actor p xs) = funds u (actor p xs)
  sysFunds : funds post (program p xs) = funds s (program p xs)
  outside : ∀ j, s.stackSp.toNat ≤ j.toNat → Outside p xs j → post.mem j = s.mem j

theorem fixed (loc : Layout s p xs)
    (x : Call s t (actor p xs) (dstB p xs) 619)
    (y : Call t u (actor p xs) (dstP p xs) 82)
    (systemFit : (coin (program p xs)).toNat+8 ≤ 2^64)
    (result : Effect s u post p xs len bb pb) :
    Stable s t u post p xs := by
  rcases loc with ⟨_,pay,_,l,_,ob,_,db,r,oa,_,da,sys,_⟩
  have below := Nat.le_trans y.stack x.stack
  have hold := result.frame
  have untouched (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat) (free : Outside p xs j) :
      post.mem j = s.mem j := by
    refine (hold j (by omega) ?_ ?_).trans (MakerInitPlace.keep x y j hi free)
    all_goals
      unfold Outside inSpanNat at free
      unfold inSpanNat data
      unfold data at db da r sys
      omega
  unfold data at db da r sys
  refine ⟨?_,?_,?_,?_,untouched⟩
  · intro j lo hi
    refine (hold j (by omega) ?_ ?_).trans (y.keep j (by have := x.stack;omega) ?_)
    · unfold inSpanNat data;omega
    · unfold inSpanNat data;omega
    · change ¬ inSpanNat (op p xs) 8 j ∧ ¬ inSpanNat (own (dstP p xs)) 130 j
      unfold inSpanNat
      constructor <;> omega
  · intro j lo hi
    apply hold j (by omega) <;> unfold inSpanNat data <;> omega
  · apply congrArg UInt64.toNat
    change post.readU64 (op p xs) = u.readU64 (op p xs)
    have fit := (dstB p xs).toNat_lt
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j lo hi
    apply hold j (by omega) <;> unfold inSpanNat data <;> omega
  · apply congrArg UInt64.toNat
    change post.readU64 (coin (program p xs)) = s.readU64 (coin (program p xs))
    apply MemBytes.readU64_of_mem_eq systemFit
    intro j lo hi
    apply untouched j (by omega)
    unfold Outside inSpanNat
    exact ⟨by omega,by omega,by omega⟩

end Program.MakerInitFrame
