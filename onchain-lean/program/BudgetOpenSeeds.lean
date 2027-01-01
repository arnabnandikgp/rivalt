import BudgetOpenInput

namespace Program.BudgetOpenSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime fresh)
open AccountView (dataPtr keyPtr ownerPtr)
open Governance (asBytes field)
open CollectSequence (bind refused)
open BankWire (message)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots slots Images)
open BankTable (descriptor member)
open StartInput (Input)
variable {q : Slots}

open BankSetupSearch (base Scratch)
open OwnerScratch

def args (s : SvmState) (q : Slots) :=
  let b := base s
  let t := {s with stackSp := b}
  let u := ((t.writeU64 (b+145) 0x657275736f707865).writeU32 (b+153) 0x7061635f).writeU64 (b+80) 0
  let v := pair u b 0 (b+145) 12
  let x := pair v b 16 (dataPtr q.m+42) 4
  pair x b 32 (b+80) 2

def prepare (q : Slots) := BudgetOpen.seeds q.m

def allocate (q : Slots) := BudgetOpen.allocate q.g q.m q.y q.z q.pid

theorem built : prepare q s = .ok (base s) (args s q) := rfl

theorem layout (room : 160 ≤ s.stackSp.toNat) (q : Slots) : Scratch s (args s q) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x657275736f707865 (by change (base s).toNat+145+8 ≤ _;omega)
  have endAt := RegisterLookup.writeFour tag 153 0x7061635f (by change (base s).toNat+153+4 ≤ _;omega)
  have zero := writeWord endAt 80 0 (by change (base s).toNat+80+8 ≤ _;omega)
  have a := writePair zero 0 (base s+145) 12 (by change (base s).toNat+0+16 ≤ _;omega)
  have c := writePair a 16 (dataPtr q.m+42) 4 (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair c 32 (base s+80) 2 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem split (h : Images s q rt f) : allocate q s =
    if f.budget.funds = 0 then ProducerSeeds.pay q.g q.y q.z q.pid 3 76 (prepare q) s
    else BudgetOpen.funded q.g q.m q.y q.z q.pid f.budget.funds s := by
  have read : AccountView.lamports q.y s = .ok f.budget.funds s := by
    simp only [AccountView.lamports,rawLoadU64,h.budget.balance]
  rw [allocate,BudgetOpen.allocate,bind read]
  simp only [beq_iff_eq]
  split <;> rfl

end Program.BudgetOpenSeeds
