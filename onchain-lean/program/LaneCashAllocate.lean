import LaneCashZone
import CollectStart

namespace Program.LaneCashAllocate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashHost (room)
open LaneCashOutcome (position)
open AccountView (dataPtr)
open BankWithdrawalIndex (ptr)
open GovernInput (Frame)
variable {s t : SvmState} {ctx j ix extra : Ptr} {a : Accounts} {ma pos : Ptr}
    {p count rec domain pid : Ptr} {k : Key}

structure Slots where
  pid : Ptr
  domain : Ptr
  pos : Ptr

variable {args : Slots}
def base (s : SvmState) := s.stackSp-472
def initialized (s : SvmState) (p : Slots) :=
  let ctx := base s
  let t := {s with stackSp := ctx}
  ((t.writeU64 ctx p.pid).writeU64 (ctx+8) p.domain).writeU64 (ctx+16) (AccountView.keyPtr p.pos)

def allocate (p : Slots) : SolanaM Ptr := do
  let ctx ← stackAlloc 472
  storeU64 ctx 0 p.pid
  storeU64 ctx 8 p.domain
  storeU64 ctx 16 (AccountView.keyPtr p.pos)
  return ctx

theorem allocated (s : SvmState) (p : Slots) :
    allocate p s = .ok (base s) (initialized s p) := by
  simp only [allocate,Bind.bind,SolanaM.bind,stackAlloc,storeU64,rawStoreU64,UInt64.add_zero]
  rfl

theorem position (room : 472 ≤ s.stackSp.toNat) :
    (base s).toNat+472 = s.stackSp.toNat := by
  rw [base,UInt64.toNat_sub_of_le s.stackSp 472 (UInt64.le_iff_toNat_le.mpr room),
    show (472:Ptr).toNat = 472 by rfl]
  omega

structure Pointers (s : SvmState) (ctx : Ptr) (p : Slots) : Prop where
  program : s.readU64 ctx = p.pid
  domain : s.readU64 (ctx+8) = p.domain
  position : s.readU64 (ctx+16) = AccountView.keyPtr p.pos

theorem pointers (p : Slots) (room : 472 ≤ s.stackSp.toNat) :
    Pointers (initialized s p) (base s) p ∧ Frame s (initialized s p) 472 := by
  have pos := position room
  have top := s.stackSp.toNat_lt
  have a : (base s+8).toNat = (base s).toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have args : (base s+16).toNat = (base s).toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  unfold initialized
  refine ⟨⟨?_,?_,SvmState.readU64_writeU64_same ..⟩,pos,?_,rfl⟩
  · repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same]
  · intro j ge
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]


theorem later {clock : RiskWire.Clock} {tail : List Raw}
    (init : CollectStart.Initialized (initialized s args) t (base s) clock tail)
    (space : 472 ≤ s.stackSp.toNat) :
    Pointers t (base s) args ∧ Frame s t 472 := by
  obtain ⟨ptr,fr⟩ := pointers args space
  have addr := position space
  have upper := s.stackSp.toNat_lt
  have word (off : Ptr) (small : off.toNat ≤ 16) :
      t.readU64 (base s+off) = (initialized s args).readU64 (base s+off) := by
    have pos : (base s+off).toNat = (base s).toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ lt => init.keep j (.inl (by omega)))
  have atZero := word 0 (by decide)
  rw [UInt64.add_zero] at atZero
  exact ⟨⟨atZero.trans ptr.program,(word 8 (by decide)).trans ptr.domain,
    (word 16 (by decide)).trans ptr.position⟩,
    by rw [init.level];exact fr.level,
    fun j ge => (init.keep j (.inr (by omega))).trans (fr.keep _ ge),init.trace.trans fr.trace⟩


def boot (args : Slots) (rec count : Ptr) : SolanaM Ptr := do
  let ctx ← allocate args
  Collect.start ctx (← AccountView.nextCursor rec) (count-9)
  return ctx

def current (ma rec ix : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 (dataPtr ma) 101) == (← loadU64 ix 17) &&
    (← loadU64 (dataPtr rec) 108) == (← loadU64 ix 25)) 6023

theorem start (domain ma pos rec ix pid count : Ptr) :
    LaneCashBody.start domain ma pos rec ix pid count = (do
      let extra ← LaneCashGuard.witnesses rec count
      current ma rec ix
      let ctx ← boot ⟨pid,domain,pos⟩ rec count
      return (ctx,extra) : SolanaM (Ptr × Ptr)) := by
  simp only [LaneCashBody.start,current,boot,allocate,GovernRole.assoc,CreateInvoke.pureBind]

end Program.LaneCashAllocate
