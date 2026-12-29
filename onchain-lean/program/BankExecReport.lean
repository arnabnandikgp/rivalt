import BankExecCross

namespace Program.BankExecReport
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (hash : Registry.Digest) :=
  let a := row s p xs
  let n := BankRegAllocation.space op
  let created := BankRegWrite.image s post p xs (dest op) n
  post.readU64 (accPtr p xs (dest op) + ABI.accDataLenOffset) = n ∧
  (∀ k : Ptr, s.stackSp.toNat ≤ k.toNat →
    Outside (accPtr p xs 0) (accPtr p xs (dest op)) n k → post.mem k = s.mem k) ∧
  post.logs = s.logs ∧
  Registry.dispatch e hash (args s p xs len) (records s p xs) =
    some (a 0 :: (middle op a ++ [created,a (system op)]),[])

theorem write {amount rent : Nat}
    (tab : Table s p xs len) (tag : Selector s p xs len op) (shape : Start xs len op)
    (call : Call s w (accPtr p xs 0) (accPtr p xs (dest op)) (BankRegAllocation.space op))
    (allocated : Allocated w (accPtr p xs 0) (accPtr p xs (dest op)) (OwnerPair.program p xs len)
      (BankRegAllocation.space op) (row s p xs 0).account.key e.runtime.clearing amount rent)
    (saved : RegisterFrame.Saved w post (accPtr p xs 0) (accPtr p xs (dest op)) out.data)
    (created : Created e (row s p xs (dest op)) out op)
    (formed : out = {(row s p xs (dest op)) with
      account := {(row s p xs (dest op)).account with program := e.runtime.clearing},data := out.data})
    (dispatch : let a := row s p xs
      Registry.dispatch e hash (BankRegTerms.terms op (args s p xs len)) (BankRegAllocation.initial op a) =
        some (a 0 :: (middle op a ++ [out,a (system op)]),[])) :
    Output s post p xs len op e hash := by
  have idx := (BankRegFresh.indices shape.fits).2.1
  have store : Store w post (accPtr p xs 1) (accPtr p xs (dest op)) 0 out.data [] :=
    ⟨saved.data,fun k high _ no => saved.outside k high no,by
      rw [OwnerTriple.noneLogged]
      exact congrArg (fun v => v.2.2.1) saved.silent⟩
  have size := created.2.2
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab idx (BankObserved.initial s) call store size
  obtain ⟨length,outEq⟩ := BankRegWrite.header tab idx (BankObserved.initial s) call store
    (e := e) size (by cases op <;> decide) (by decide) allocated
  rw [OwnerTriple.noneLogged] at logs
  refine ⟨length,fun k high no => keep k high no (by unfold inSpanNat;omega),logs,?_⟩
  rw [canonical tag shape.fits,allRows s p shape.fits,outEq.trans formed.symm]
  exact dispatch

theorem settled (i : Engine.Inputs) (input : BankInput s p xs len i.env keys op)
    (shape : Start xs len op) (uniq : BankOriginal.Unique xs)
    (link : Linked s p xs len op i.env i.digest)
    (profile : Profile (CreateRent.schedule s.rent) i.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent (BankRegAllocation.space op))
    (ok : RegisterWire.entry p s = .ok () t) :
    BankRegSettlement.Projected s t p xs len op i := by
  have idx := (BankRegFresh.indices shape.fits).2.1
  have first := (BankRegFresh.indices shape.fits).1
  refine BankRegSettlement.settled i input.wire input.selector (fun _ => link)
    ⟨input.wire.wire,input.wire.low,uniq⟩ ?_ profile price ok
  rw [BankAlias.named input.canonical uniq idx,BankAlias.named input.canonical uniq first]
  exact Ne.symm ((BankAlias.distinct input.canonical).mp uniq _ idx 0 (by cases op <;> decide))

end Program.BankExecReport
