import CollectStart
import CashWitness

namespace Program.CollectAllocate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset
open CashAccountsRead

/-! The occupied branch of the original cash entry allocates a
1,440-byte context and records the program, domain and margin key. -/
def base (s : SvmState) := s.stackSp-1440
def prepare (s : SvmState) (p : Slots) :=
  let ctx := base s
  let t := {s with stackSp := ctx}
  ((t.writeU64 ctx p.pid).writeU64 (ctx+8) p.d).writeU64 (ctx+16) (AccountView.keyPtr p.m)

def allocate (p : Slots) : SolanaM Ptr := do
  let ctx ← stackAlloc 1440
  storeU64 ctx 0 p.pid
  storeU64 ctx 8 p.d
  storeU64 ctx 16 (AccountView.keyPtr p.m)
  return ctx

def active (p : Slots) (amount count slots : Ptr) : SolanaM Unit := do
  let ctx ← allocate p
  Collect.start ctx (← AccountView.nextCursor p.tok) (count-9)
  Collect.cross ctx (AccountView.dataPtr p.m) (AccountView.dataPtr p.l) amount slots

def actual (p : Slots) (amount count slots : Ptr) : SolanaM Unit := do
  let ctx ← stackAlloc 1440
  storeU64 ctx 0 p.pid
  storeU64 ctx 8 p.d
  storeU64 ctx 16 (AccountView.keyPtr p.m)
  Collect.start ctx (← AccountView.nextCursor p.tok) (count-9)
  Collect.cross ctx (AccountView.dataPtr p.m) (AccountView.dataPtr p.l) amount slots

theorem equal (p : Slots) (amount count slots : Ptr) :
    actual p amount count slots = active p amount count slots := by
  simp only [actual,active,allocate,GovernRole.assoc,CreateInvoke.pureBind]

theorem allocated (s : SvmState) (p : Slots) :
    allocate p s = .ok (base s) (prepare s p) := by
  simp only [allocate,Bind.bind,SolanaM.bind,stackAlloc,storeU64,rawStoreU64,UInt64.add_zero]
  rfl

variable {s t : SvmState} {p : Slots} {m : Raw} {ctx : Ptr}

theorem branch (im : OwnerProof.MarginImage s (AccountView.dataPtr p.m) m)
    (session : word m (154+96*Wire.read m.data 150 4) = 0)
    (occupied : ¬ CashDecoded.Clear m) (amount count : Ptr) :
    CashRoute.portfolio p amount count s =
      active p amount count (UInt64.ofNat (Wire.read m.data 150 4)) s := by
  have flat := CashFlat.decision im session
  have off : Venue.Owner.clear m = false :=
    Bool.eq_false_iff.mpr (fun h => occupied ((CashFlat.clear m).mp h))
  rw [off] at flat
  have sess := im.session.trans session
  have word : UInt64.ofNat (Wire.read m.data 150 4) =
      (s.readU32 (AccountView.dataPtr p.m+150)).toUInt64 := by
    rw [← im.count,← UInt32.toNat_toUInt64,UInt64.ofNat_toNat]
  rw [word,← equal]
  simp only [CashRoute.portfolio,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    UInt64.mul_comm _ 96,sess,beq_self_eq_true,
    show ∀ t, SolanaM.require true 6042 t = .ok () t from fun _ => rfl,
    flat,show CashFlat.flag false = 0 by rfl,show ((0:Ptr) == 1) = false by decide,
    Bool.false_eq_true,ite_false,actual]

theorem position (room : 1440 ≤ s.stackSp.toNat) :
    (base s).toNat+1440 = s.stackSp.toNat := by
  rw [base,UInt64.toNat_sub_of_le s.stackSp 1440 (UInt64.le_iff_toNat_le.mpr room),
    show (1440:Ptr).toNat = 1440 by rfl]
  omega

structure Pointers (s : SvmState) (ctx : Ptr) (p : Slots) : Prop where
  program : s.readU64 ctx = p.pid
  domain : s.readU64 (ctx+8) = p.d
  margin : s.readU64 (ctx+16) = AccountView.keyPtr p.m

theorem pointers (p : Slots) (room : 1440 ≤ s.stackSp.toNat) :
    Pointers (prepare s p) (base s) p ∧ Frame s (prepare s p) 1440 := by
  have pos := position room
  have top := s.stackSp.toNat_lt
  have a : (base s+8).toNat = (base s).toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have b : (base s+16).toNat = (base s).toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  unfold prepare
  refine ⟨⟨?_,?_,SvmState.readU64_writeU64_same ..⟩,pos,?_,rfl⟩
  · repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same]
  · intro j ge
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

end Program.CollectAllocate
