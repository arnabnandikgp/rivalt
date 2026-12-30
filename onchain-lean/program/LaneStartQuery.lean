import LaneStartPublishedData

namespace Program.LaneStartQuery
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck LaneStartWire
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {r k ip b a pid n disc : Ptr} {reg market pos book price : Raw}
    {find : Find} {id : Key}

open LaneStartSearch LaneStartPublished LaneStartPublishedData

def confirm (tail : SolanaM Unit) : SvmStep Ptr → SvmStep Unit
  | .err c v => .err c v
  | .ok rc v => if rc == 0 then tail v else .err 6014 v

theorem lookup {dest bump : Ptr} {step : SvmStep Ptr} {tail : SolanaM Unit} {used : Nat}
    {P : Prop} {answer : Key × UInt8}
    (kept : ∀ t, step = .ok 0 t → Frame s t used)
    (fields : ∀ t, Frame s t used → ∀ u, tail t = .ok () u ↔
      ((BankWire.identity (readPubkey t dest),t.readU8 bump) = answer ∧ P) ∧ u = t) :
    Spec s (confirm tail step) used (response dest bump step = some answer ∧ P) := by
  cases step with
  | err c v =>
    constructor
    · simp [GovernProof.Success,confirm,response]
    · intro t ok;contradiction
  | ok rc v =>
    by_cases valid : rc = 0
    · subst rc
      have fr := kept v rfl
      change Spec s (tail v) used (some (BankWire.identity (readPubkey v dest),v.readU8 bump) =
        some answer ∧ P)
      constructor
      · simp [GovernProof.Success,fields v fr]
      · intro t ok
        rw [(fields v fr t).mp ok |>.2]
        exact fr
    · simp only [confirm,response,beq_iff_eq,valid,ite_false]
      constructor
      · simp [GovernProof.Success]
      · intro t ok;contradiction

def bookQuery (r k ip b : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 96
  storeU64 buf 48 0x6b6f6f62
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (dataPtr r+46) 32
  Owner.seed buf 32 (keyPtr ip) 32
  SolanaM.require ((← tryFindProgramAddress buf 3 (dataPtr r+110) (buf+56) (buf+88)) == 0) 6014
  bookFields r k ip b buf

def priceQuery (r b a : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 80
  storeU64 buf 32 0x6563697270
  Owner.seed buf 0 (buf+32) 5
  Owner.seed buf 16 (keyPtr b) 32
  SolanaM.require ((← tryFindProgramAddress buf 2 (dataPtr r+110) (buf+40) (buf+72)) == 0) 6014
  priceFields b a buf


theorem confirmed (search : SolanaM Ptr) (tail : SolanaM Unit) (v : SvmState) :
    (do SolanaM.require ((← search) == 0) 6014;tail) v = confirm tail (search v) := by
  cases eq : search v with
  | err => simp only [Bind.bind,SolanaM.bind,eq,confirm]
  | ok rc t =>
    by_cases h : rc = 0 <;> simp [confirm,Bind.bind,SolanaM.bind,SolanaM.require,h,eq,SolanaM.pure,SolanaM.fail]

theorem bookCheck :
    bookQuery r k ip b s = confirm (bookFields r k ip b (s.stackSp-96)) (bookStep s r ip) :=
  confirmed (tryFindProgramAddress (s.stackSp-96) 3 (dataPtr r+110)
    (s.stackSp-96+56) (s.stackSp-96+88)) (bookFields r k ip b (s.stackSp-96)) (bookArgs s r ip)

theorem priceCheck :
    priceQuery r b a s = confirm (priceFields b a (s.stackSp-80)) (priceStep s r b) :=
  confirmed (tryFindProgramAddress (s.stackSp-80) 2 (dataPtr r+110)
    (s.stackSp-80+40) (s.stackSp-80+72)) (priceFields b a (s.stackSp-80)) (priceArgs s b)

end Program.LaneStartQuery
