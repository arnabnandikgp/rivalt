import BankFundFrame
import BankSetupOutput

namespace Program.BankFundResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
open BankFundLinked ObserveFundHost
variable {oracle : Key} {lookup : Derive}
open CreateBank BankFundDecision
variable {post : SvmState} {x y r : Raw} {ys zs : Bytes}
open BankFundFrame BankFundHeader

variable (h : BankFundService.Runtime s p xs len e keys)
    (sel : (BankWire.message s p xs len).take 8 = fundTag)

def snapshot (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Raw :=
  BankSetupOutput.image post (accPtr p xs 5) (row s p xs 5) 243

def createdRow (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i n : Nat) : Raw :=
  let old := row s p xs i
  let owner := identity (readPubkey post (AccountView.ownerPtr (accPtr p xs i)))
  {old with account := {old.account with program := owner}
            data := bytes post (AccountView.dataPtr (accPtr p xs i)) n}

abbrev pre (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,
    row s p xs 5,row s p xs 6,row s p xs 7,row s p xs 8]

abbrev output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,
    snapshot s post p xs,createdRow s post p xs 6 283,createdRow s post p xs 7 150,row s p xs 8]

structure Written (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len num : Ptr)
    (e : Env) (oracle : Key) (lookup : Derive) : Prop where
  form : ObserveTerms.Form (args s p xs len) num
  first : Header post (accPtr p xs 6) 283 e.runtime.clearing
  second : Header post (accPtr p xs 7) 150 e.runtime.clearing
  frame : Only s post p xs
  quiet : post.logs = s.logs
  host : Observation.dispatch e oracle lookup (args s p xs len) (pre s p xs) =
    some (output s post p xs,[])
  initial : BankSetupState.Initial e (args s p xs len) num
    (snapshot s post p xs) (createdRow s post p xs 6 283) (createdRow s post p xs 7 150)

theorem createdEq {size : Ptr} (head : Header post (accPtr p xs i) size e.runtime.clearing)
    (len : bs.length = n) (im : BytesAt post (AccountView.dataPtr (accPtr p xs i)) bs) :
    createdRow s post p xs i n = initialized e (row s p xs i) bs := by
  subst n
  simp only [createdRow,initialized,head.owner,BankWire.readback _ _ _ im]

include h sel

theorem written (body : Body xs (receiver s p xs len)) (form : ObserveTerms.Form (args s p xs len) num)
    (ok : ObserveSetup.entry p s = .ok () post) (oracle : Key) (lookup : Derive) :
    Written s post p xs len num e oracle lookup := by
  have link := BankFundLinked.link body h sel form
  rw [route link.serialized link.wide link.count link.form link.bytes,link.eq,ObserveFundRoute.run] at ok
  obtain ⟨t,v,w,yes,both,check,last⟩ := ok
  have admin := (ObserveAccess.authorized link.admin 6007).iff.mp ⟨_,yes⟩
  obtain ⟨b,k,alloc⟩ := paid (link.bank t yes) both
  obtain ⟨_,rf,kf,rx,kx⟩ := alloc.allowed
  have riskView := link.risk t v yes both
  have rule := ObserveAccess.snapshot riskView
  have vars := rule.iff.mp ⟨w,check⟩
  have done := ObserveFundFinish.complete (link.inputs t v yes both) (rule.frame w check)
    riskView.account riskView.len alloc.terms alloc.state
  have good := done.1 post last
  obtain ⟨z,step,saved⟩ := done.2 good
  rw [step] at last
  cases last
  let m := row s p xs 3
  let ix := args s p xs len
  have host : Observation.dispatch e oracle lookup ix (pre s p xs) =
      some ([row s p xs 0,row s p xs 1,row s p xs 2,m,row s p xs 4,change (row s p xs 5) e ix,
        initialized e (row s p xs 6) (ObserveFundHost.data m b ix num),
        initialized e (row s p xs 7) (ObserveFundRecord.record m k true),row s p xs 8],[]) :=
    (ObserveFundHost.host form ..).mpr ⟨b,k,⟨admin,rf,kf,rx,kx,vars,good⟩,rfl,rfl,rfl⟩
  have init := BankSetupState.initial form host
  obtain ⟨only,silent⟩ := BankFundFrame.frame body h yes both saved init.riskSize init.fundSize
  obtain ⟨one,two⟩ := BankFundFrame.headers body h yes both saved init.riskSize init.fundSize
  obtain ⟨_,_,writes⟩ := saved.writes
  have snap : snapshot s post p xs = change (row s p xs 5) e ix := by
    have sz : (change (row s p xs 5) e ix).data.length = 243 := init.riskSize
    have read : bytes post (AccountView.dataPtr (accPtr p xs 5)) 243 = (change (row s p xs 5) e ix).data := by
      rw [← sz]
      exact BankWire.readback _ _ _ writes.left
    simp only [snapshot,BankSetupOutput.image,read]
    rfl
  have f := createdEq (s := s) one init.fundSize writes.right
  have a := createdEq (s := s) two init.accSize saved.state
  have eq : Observation.dispatch e oracle lookup ix (pre s p xs) = some (output s post p xs,[]) := by
    rw [output,snap,f,a]
    exact host
  exact ⟨form,one,two,only,silent,eq,BankSetupState.initial form eq⟩

end Program.BankFundResult
