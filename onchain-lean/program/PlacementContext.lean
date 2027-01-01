import PlacementPagePass

namespace Program.PlacementContext
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}

open PlacementPositionRoute (init request)
open PlacementPagePass (proceed)

def base (s : SvmState) := s.stackSp-424

def staged (s : SvmState) (pid first n bits : Ptr) :=
  let ctx := base s
  let t := {s with stackSp := ctx}
  let t := (t.writeU64 ctx pid).writeU64 (ctx+24) n
  (t.writeU64 (ctx+32) bits).writeU64 (ctx+152) first

structure Pointers (s : SvmState) (ctx pid first n bits : Ptr) : Prop where
  program : s.readU64 ctx = pid
  count : s.readU64 (ctx+24) = n
  used : s.readU64 (ctx+32) = bits
  start : s.readU64 (ctx+152) = first
  stack : s.stackSp = ctx

theorem setup (pid first n bits : Ptr) (room : 424 ≤ s.stackSp.toNat) :
    Pointers (staged s pid first n bits) (base s) pid first n bits ∧
      Frame s (staged s pid first n bits) 424 := by
  have pos : (base s).toNat+424 = s.stackSp.toNat := by
    rw [base,u64_sub_toNat_noWrap (by exact room),show (424:Ptr).toNat = 424 by rfl];omega
  have top := s.stackSp.toNat_lt
  have a : (base s+24).toNat = (base s).toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have b : (base s+32).toNat = (base s).toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have c : (base s+152).toNat = (base s).toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  unfold staged
  refine ⟨⟨?_,?_,?_,SvmState.readU64_writeU64_same ..,rfl⟩,pos,?_,rfl⟩
  · repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
  · repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same]
  · intro j ge
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

def state (z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (mask i : Ptr) :=
  staged z (OwnerPair.program p xs len) (accPtr p xs 10) (count xs) (mask ||| (1 <<< i))

theorem allocated (z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (mask i : Ptr) :
    init p len xs mask i z = .ok (base z) (state z p len xs mask i) := by
  simp only [init,PlacementDeparture.setup,Bind.bind,SolanaM.bind,stackAlloc,storeU64,
    rawStoreU64,UInt64.add_zero]
  rfl

theorem run : proceed s t p len clock xs mask i b z =
    request s t p len clock xs mask i (base z) b (state z p len xs mask i) := by
  rw [proceed,bind (allocated z p len xs mask i)]

end Program.PlacementContext
