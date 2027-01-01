import CancelAliasWalk
import CancelWalkSigned

namespace Program.CancelAliasSetup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementIndividualSetup (base allocated alloc)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i m n : Nat} {corrected packed : Bool}


open CollectSequence (bind refused)
open CancelWalkBank (book Tail)
open CancelEntryCross (keeper)
open CancelAliasWindow (Window)
open PlacementCrossSetup (staged initialized)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (room : 4928 ≤ s.stackSp.toNat)
include h got room

def initial (w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (clock : Ptr) :=
  staged (allocated w) (base w) (accPtr p xs 1) (OwnerPair.program p xs len)
    (accPtr p xs 7) (count xs) clock

omit got in
theorem ready {clock : Ptr} (prior : Frame s w 600)
    (levelEq : w.stackSp = clock) (fit : clock.toNat+40 ≤ 2^64)
    (fixed : CancelGateInput.Input s p xs len e) (limit : xs.length ≤ 71) :
    Window s (initial w p len xs clock) p xs len (base w) 856 ∧
    BytesAt (initial w p len xs clock) (dataPtr (accPtr p xs 4)) (rows s p xs).ma.data := by
  have level := prior.level
  obtain ⟨_,top⟩ := alloc (z:=w) (by omega)
  have lo : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have saved := PlacementCrossSetup.stored (allocated w) (accPtr p xs 1)
    (OwnerPair.program p xs len) (accPtr p xs 7) (count xs) (ctx:=base w)
    (clock:=clock) (by omega) (by rw [← levelEq];omega) fit
  have afterSetup : Frame w (initial w p len xs clock) 256 :=
    ⟨top,fun j ge => saved.keep j (.inr (by omega)),rfl⟩
  have frame := compose prior afterSetup
  have clear : (initial w p len xs clock).readU64 (base w+32) = 0 := saved.words.unused
  refine ⟨⟨⟨h.bank,frame,fixed.many,limit,saved.words.number,saved.start,
    by omega,?_⟩,Nat.le_refl _,by omega⟩,?_⟩
  · rw [clear];exact CancelAliasMask.empty _
  · exact (after (CancelGateInput.images fixed).ma frame).bytes

theorem original (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (cap : PlaceIndex.count (rows s p xs).ma ≤ 16)
    {total : Ptr} (ok : keeper p len xs u total (stamp u) = .ok true v) :
    Original xs := by
  have more := got.fixed.bank.cap
  have less := got.fixed.bank.remaining
  have rd := got.fixed.lookup.clock
  obtain ⟨win,im⟩ := ready h room got.fixed.bank.frame rd.level rd.fit
    got.fixed.bank.input (by omega)
  have bound := PlaceVector.countAt im got.fixed.bank.size
  have session := CancelKeeperGate.checkedSession got.fixed.bank.margin got.fixed.bank.size cap
  have first : stackAlloc 256 (stamp u) = .ok (base (stamp u)) (allocated (stamp u)) := rfl
  unfold keeper CancelKeeperWalk.cross at ok
  split at session
  · rw [bind session,bind first,bind (initialized ..),bind (RouteRule.intLoad ..),
      bind (RouteRule.wordLoad ..),← CancelWalkResult.split] at ok
    have small : ((initial (stamp u) p len xs (ptr u)).readU32 (dataPtr (accPtr p xs 4)+150)).toUInt64.toNat ≤ 16 :=
      by rw [bound];exact cap
    exact (CancelAliasWalk.scanned (b:=book s u p xs e dir map)
      win (by omega) small ok).2 rfl
  · rw [refused session] at ok
    contradiction

end Program.CancelAliasSetup
