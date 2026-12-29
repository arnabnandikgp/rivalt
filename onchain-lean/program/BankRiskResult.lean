import BankRiskDecision

namespace Program.BankRiskResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open CreateBank BankRiskBank
variable {keys : Nat → Key} {oracle : Key} {lookup : Derive}
open BankRiskDecision BankSetupMap
variable {post w : SvmState} {bs : Bytes}

/- Inspect the header and all destination bytes after the final stores.
The serializer's original length cannot be used for the created account. -/
def image (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Raw :=
  let old := row s p xs 5
  let owner := identity (readPubkey t (AccountView.ownerPtr (accPtr p xs 5)))
  {old with
    account := {old.account with program := owner}
    data := bytes t (AccountView.dataPtr (accPtr p xs 5)) 243}

def Only (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat → Outside (accPtr p xs 0) (accPtr p xs 5) 243 k →
    t.mem k = s.mem k

theorem width {d m st : Raw} (ms : m.data.length = 83) (ss : st.data.length = 51)
    (b : UInt8) (limit : UInt16) (next : Nat) :
    (ObserveRisk.record d m st limit b next).length = 243 := by
  simp [ObserveRisk.record,Creation.zeros,Governance.field,asBytes,Wire.width,ms,ss]

variable (tab : Table s p xs len) (idx : 5 < xs.length)
    (authFrame : Frame s t 336) (call : Call t w (accPtr p xs 0) (accPtr p xs 5) 243)
    (save : ObserveRiskFinish.Saved w post (slots p xs len) bs)
include tab idx authFrame call save

theorem frame (sz : bs.length = 243) : Only s post p xs ∧ post.logs = s.logs := by
  have lev := authFrame.level
  have low := call.stack
  have quiet : post.logs = w.logs := congrArg (fun v => v.2.2.1) (save.writes.quiet.trans save.clock.trace)
  have silent : t.logs = s.logs := congrArg (fun v => v.2.2.1) authFrame.trace
  refine ⟨?_,quiet.trans (call.logs.trans silent)⟩
  intro k high away
  have outside : ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 5)) bs.length k := by
    have bound := away.2
    unfold inSpanNat at bound ⊢
    rw [BankSetupRegion.owner tab idx,show (243:Ptr).toNat = 243 by rfl] at bound
    rw [sz,(BankTable.bound tab idx).data]
    omega
  exact (save.writes.frame k outside).trans ((save.clock.keep k (by omega)).trans
    ((call.keep k (by omega) away).trans (authFrame.keep k high)))

theorem header {payer : Key} {cash fee : Nat} (sz : bs.length = 243)
    (alloc : Allocated w (accPtr p xs 0) (accPtr p xs 5) (OwnerPair.program p xs len) 243
      payer e.runtime.clearing cash fee) :
    post.readU64 (accPtr p xs 5 + ABI.accDataLenOffset) = 243 ∧
    image s post p xs =
      {(row s p xs 5) with account := {(row s p xs 5).account with program := e.runtime.clearing},data := bs} := by
  have lev := authFrame.level
  have low := call.stack
  have lo := (bound tab idx).base
  have sp := tab.below
  have off := (bound tab idx).data
  have room : (accPtr p xs 5).toNat+88 ≤ 2^64 := by
    have := (AccountView.dataPtr (accPtr p xs 5)).toNat_lt
    omega
  have same : BankFrame.same w post (accPtr p xs 5) 88 := by
    intro k first last
    have no : ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 5)) bs.length k := by
      unfold inSpanNat;omega
    exact (save.writes.frame k no).trans (save.clock.keep k (by omega))
  refine ⟨(BankFrame.word same room 80 (by decide)).trans alloc.length,?_⟩
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs 5)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs 5)) :=
    BankFrame.pubkey same room 40 (by decide)
  have program : identity (readPubkey w (AccountView.ownerPtr (accPtr p xs 5))) = e.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have data : bytes post (AccountView.dataPtr (accPtr p xs 5)) 243 = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ save.writes.data
  simp only [image,owner,program,data]

end Program.BankRiskResult
