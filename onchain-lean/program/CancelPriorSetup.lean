import CancelPriorReceipt
import CancelWalkBank
import PlacementContext

namespace Program.CancelPriorSetup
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
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
variable {clock dom pid first num ctx : Ptr}

def staged (s : SvmState) (dom pid first num clock i : Ptr) :=
  let ctx := base s
  let v := PlacementCrossSetup.staged {s with stackSp := ctx} ctx dom pid first num clock
  v.writeU64 (ctx+32) (1 <<< i)

def setup (dom pid first num clock i : Ptr) : SolanaM Ptr := do
  let ctx ← stackAlloc 424
  PlacementMarkets.setup ctx dom pid first num clock
  storeU64 ctx 32 (1 <<< i)
  return ctx

theorem run : setup dom pid first num clock i s =
    .ok (base s) (staged s dom pid first num clock i) := by
  have alloc : stackAlloc 424 s = .ok (base s) {s with stackSp := base s} := rfl
  rw [setup,bind alloc,bind (PlacementCrossSetup.initialized ..)]
  rfl

theorem frame (room : 424 ≤ s.stackSp.toNat) (cap : s.stackSp.toNat ≤ 0x400000000)
    (level : s.stackSp.toNat ≤ clock.toNat) (fit : clock.toNat+40 ≤ 2^64) :
    Frame s (staged s dom pid first num clock i) 424 ∧
    Pointers (staged s dom pid first num clock i) (base s) pid first num (1 <<< i) := by
  have top : (base s).toNat+424 = s.stackSp.toNat := by
    rw [base,u64_sub_toNat_noWrap (by exact room),show (424:Ptr).toNat = 424 by rfl];omega
  have saved := PlacementCrossSetup.stored {s with stackSp := base s} dom pid first num
    (ctx:=base s) (clock:=clock) (by omega) (by omega) fit
  have a : (base s+24).toNat = (base s).toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have b : (base s+32).toNat = (base s).toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have c : (base s+152).toNat = (base s).toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  unfold staged
  refine ⟨⟨top,?_,rfl⟩,?_,?_,SvmState.readU64_writeU64_same ..,?_,rfl⟩
  · intro j ge
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact saved.keep j (.inr (by omega))
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact saved.words.program
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact saved.words.number
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact saved.start

end Program.CancelPriorSetup
