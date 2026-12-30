import BankReleaseWitness

namespace Program.BankReleaseAllocate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}
def base (s : SvmState) := s.stackSp-432
def prepare (s : SvmState) (p : ReleaseRoute.Slots) :=
  let ctx := base s
  let t := {s with stackSp := ctx}
  ((t.writeU64 ctx p.pid).writeU64 (ctx+8) p.d).writeU64 (ctx+16) (AccountView.keyPtr p.pos)

def allocate (p : ReleaseRoute.Slots) : SolanaM Ptr := do
  let ctx ← stackAlloc 432
  storeU64 ctx 0 p.pid
  storeU64 ctx 8 p.d
  storeU64 ctx 16 (AccountView.keyPtr p.pos)
  return ctx

theorem allocated (s : SvmState) (p : ReleaseRoute.Slots) :
    allocate p s = .ok (base s) (prepare s p) := by
  simp only [allocate,Bind.bind,SolanaM.bind,stackAlloc,storeU64,rawStoreU64,UInt64.add_zero]
  rfl

theorem position (room : 432 ≤ s.stackSp.toNat) :
    (base s).toNat+432 = s.stackSp.toNat := by
  rw [base,UInt64.toNat_sub_of_le s.stackSp 432 (UInt64.le_iff_toNat_le.mpr room),
    show (432:Ptr).toNat = 432 by rfl]
  omega

structure Pointers (s : SvmState) (ctx : Ptr) (p : ReleaseRoute.Slots) : Prop where
  program : s.readU64 ctx = p.pid
  domain : s.readU64 (ctx+8) = p.d
  position : s.readU64 (ctx+16) = AccountView.keyPtr p.pos

theorem pointers (p : ReleaseRoute.Slots) (room : 432 ≤ s.stackSp.toNat) :
    Pointers (prepare s p) (base s) p ∧ Frame s (prepare s p) 432 := by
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


def boot (b : ReleaseRoute.Slots) (count : Ptr) : SolanaM Ptr := do
  let ctx ← allocate b
  Collect.start ctx (← AccountView.nextCursor b.ledger) (count-7)
  return ctx

theorem startup :
    ReleaseRoute.start b count =
      (ReleaseRoute.inspect b >>= fun _ => boot b count) := by
  simp only [ReleaseRoute.start,boot,allocate,GovernRole.assoc,CreateInvoke.pureBind]

theorem later {clock : RiskWire.Clock} {tail : List Raw}
    (init : CollectStart.Initialized (prepare s b) t (base s) clock tail)
    (space : 432 ≤ s.stackSp.toNat) :
    Pointers t (base s) b ∧ Frame s t 432 := by
  obtain ⟨ptr,fr⟩ := pointers b space
  have addr := position space
  have upper := s.stackSp.toNat_lt
  have word (off : Ptr) (small : off.toNat ≤ 16) :
      t.readU64 (base s+off) = (prepare s b).readU64 (base s+off) := by
    have pos : (base s+off).toNat = (base s).toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega)
      (fun j _ lt => init.keep j (.inl (by omega)))
  have atZero := word 0 (by decide)
  rw [UInt64.add_zero] at atZero
  exact ⟨⟨atZero.trans ptr.program,(word 8 (by decide)).trans ptr.domain,
    (word 16 (by decide)).trans ptr.position⟩,
    by rw [init.level];exact fr.level,
    fun j ge => (init.keep j (.inr (by omega))).trans (fr.keep _ ge),init.trace.trans fr.trace⟩

end Program.BankReleaseAllocate
