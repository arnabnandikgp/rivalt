import FirmEnrollInput

namespace Program.FirmEnrollLedger
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)
open FirmEnrollAccess
open FirmEnrollInput

abbrev readBook (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  BankRegWrite.image s post p xs 5 1750

def ledger (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),funds s (payer p xs) - cost s 1750,funds s (accPtr p xs 2),
    funds s (accPtr p xs 3),funds s (lane p xs),cost s 1750,funds s (system p xs)]

structure Written (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (out : Raw) : Prop where
  scope : Scope s post p xs
  length : post.readU64 (dest p xs+ABI.accDataLenOffset) = 1750
  record : readBook s post p xs = out
  fundsEq : balances post p xs = ledger s p xs
  quiet : post.logs = s.logs

structure Save (t post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (out : Raw) : Prop where
  bytes : BytesAt post (targetBook p xs) out.data
  level : post.stackSp.toNat ≤ t.stackSp.toNat
  keep : ∀ j, t.stackSp.toNat ≤ j.toNat → ¬inSpanNat (targetBook p xs) 1750 j → post.mem j = t.mem j
  quiet : traceOf post = traceOf t

theorem saved (fr : Frame u w 328) (chunk : FundChunk.Chunk w post (targetBook p xs) 1750 out.data)
    (im : FundChunk.Chunk t u (targetBook p xs) 1750 (proto s p xs e bump).data) :
    Save t post p xs out := by
  refine ⟨chunk.write.data,by rw [chunk.level,← im.level];have := fr.level;omega,?_,
    chunk.write.quiet.trans (fr.trace.trans im.write.quiet)⟩
  intro j lo away
  exact (chunk.frame _ away).trans ((fr.keep _ (by rw [im.level];exact lo)).trans (im.frame _ away))

include h many tag opened

theorem kept (write : Save t post p xs out) :
    Scope s post p xs ∧ BankFrame.same t post (dest p xs) 88 ∧
      funds post (payer p xs) = funds t (payer p xs) ∧ post.logs = s.logs := by
  have call := (h.call many tag t bump opened).1
  have tab := table h
  have level := call.stack
  have idx : 5 < xs.length := by omega
  have off : (targetBook p xs).toNat = (dest p xs).toNat+88 := (BankTable.bound tab idx).data
  have hi : s.stackSp.toNat ≤ (dest p xs).toNat := Nat.le_trans tab.below (BankTable.bound tab idx).base
  have debit := BankSetupSpace.pay tab (i := 1) (by omega)
  have left : (accPtr p xs 1+ABI.accLamportsOffset).toNat+8 ≤ (targetBook p xs).toNat :=
    BankSetupSpace.before tab (by decide) (by omega)
  have stay : BankFrame.same t post (accPtr p xs 1 + ABI.accLamportsOffset) 8 := by
    intro j lo endAt
    exact write.keep j (by omega) (by unfold inSpanNat;omega)
  have fit := (targetBook p xs).toNat_lt
  refine ⟨⟨Nat.le_trans write.level level,?_⟩,?_,?_,
    (congrArg (fun v => v.2.2.1) write.quiet).trans call.logs⟩
  · intro j low away
    exact (write.keep j (by omega) (apart tab many j away)).trans (call.keep j low away)
  · intro j lo high
    exact write.keep j (by omega) (by unfold inSpanNat;omega)
  · simpa [funds,payer] using congrArg UInt64.toNat (BankFrame.word stay (by omega) 0 (by decide))

theorem readback (write : Save t post p xs out)
    (done : result s p xs len (rt s env addr).env bump = some out)
    (effect : FirmInstalled.Installed (proto s p xs (rt s env addr).env bump) out
      (body s p xs len) (depth s p xs)) :
    Written s post p xs out := by
  obtain ⟨scope,header,cash,logs⟩ := kept h many tag opened write
  have tab := table h
  have alloc := allocated h many tag opened
  have fit := MakerInitRead.fit tab (i := 5) (by omega)
  have owner : readPubkey post (AccountView.ownerPtr (dest p xs)) =
      readPubkey t (AccountView.ownerPtr (dest p xs)) := BankFrame.pubkey header fit 40 (by decide)
  have id : BankWire.identity (readPubkey t (AccountView.ownerPtr (dest p xs))) = env.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have bs := BankWire.readback _ _ _ write.bytes
  rw [effect.length] at bs
  have fee : funds post (dest p xs) = cost s 1750 :=
    (congrArg UInt64.toNat (BankFrame.word header fit 72 (by decide))).trans alloc.credit
  have other (i : Nat) (hi : i < xs.length) (a : i ≠ 1) (b : i ≠ 5) :=
    (retained tab many hi a b scope).2
  refine ⟨scope,(BankFrame.word header fit 80 (by decide)).trans alloc.length,?_,?_,logs⟩
  · obtain ⟨_,_,_,_,_,rfl⟩ := FirmReplace.decision.mp done
    unfold readBook BankRegWrite.image
    dsimp only
    unfold targetBook data dest at bs
    unfold dest at owner id
    rw [owner,id,show (1750 : Ptr).toNat = 1750 by rfl,bs]
    rfl
  · rw [balances,ledger,cash,alloc.debit,fee]
    unfold lane system
    rw [other 0 (by omega) (by decide) (by decide),other 2 (by omega) (by decide) (by decide),
      other 3 (by omega) (by decide) (by decide),other 4 (by omega) (by decide) (by decide),
      other 6 (by omega) (by decide) (by decide)]

end Program.FirmEnrollLedger
