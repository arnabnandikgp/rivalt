import BankFundDecision

namespace Program.BankFundHeader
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

structure Header (v : SvmState) (q size : Ptr) (id : Key) : Prop where
  owner : identity (readPubkey v (AccountView.ownerPtr q)) = id
  length : v.readU64 (q+ABI.accDataLenOffset) = size

theorem carry {size : Ptr} {id : Key} (head : Header t q size id)
    (same : BankFrame.same t u q 88) (fit : q.toNat + 88 ≤ 2^64) : Header u q size id :=
  ⟨(congrArg identity (BankFrame.pubkey same fit 40 (by decide))).trans head.owner,
    (BankFrame.word same fit 80 (by decide)).trans head.length⟩

variable (tab : Table s p xs len)
include tab

theorem created {o a m sys : Raw} (idx : i < xs.length)
    (ok : ObserveFundRecord.Created t u g (accPtr p xs i) pid e o m a sys acc b) :
    Header u (accPtr p xs i) (ObserveFundRecord.space acc) e.runtime.clearing := by
  obtain ⟨w,alloc,save⟩ := ok.written
  have owner : identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) = e.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have pos := (bound tab idx).data
  have high := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
  apply carry ⟨owner,alloc.length⟩ _ (by omega)
  intro k l r
  exact save.frame k (by unfold inSpanNat;omega)

omit tab in
theorem allocated (body : Body xs (receiver s p xs len)) (h : BankFundService.Runtime s p xs len e keys)
    (yes : auth (slots p xs len) s = .ok () t) (both : Both t v (slots p xs len)) :
    Header v (accPtr p xs 6) 283 e.runtime.clearing ∧
    Header v (accPtr p xs 7) 150 e.runtime.clearing := by
  obtain ⟨u,op,next⟩ := both
  have bank := BankFundBank.linked body h yes
  obtain ⟨b,one⟩ := ObserveFundRecord.created bank.first op
  obtain ⟨k,two⟩ := ObserveFundRecord.created (bank.second u op) next
  have table := (context body h).table
  have cnt := body.count
  have lev := (start body h yes).level
  have down := (first body h yes op).depth
  have low := table.below
  have same := BankFundPlace.retained (acc := true) h.serialized cnt body.parents body.acc (by omega)
    (second body h yes op next) (i := 6) (by decide) (by decide) body.fund
  have fit := (bound table (i := 6) (by omega)).data
  have high := (AccountView.dataPtr (accPtr p xs 6)).toNat_lt
  exact ⟨carry (created table (i := 6) (by omega) one) same (by omega),
    created table (i := 7) (by omega) two⟩

end Program.BankFundHeader
