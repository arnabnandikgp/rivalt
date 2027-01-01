import JournalOpenInput

namespace Program.JournalOpenSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
open CollectSequence (bind)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open BankSetupSearch (base Scratch)
open OwnerScratch

def args (s : SvmState) (q : Slots) :=
  let b := base s
  let t := {s with stackSp := b}
  let u := ((t.writeU64 (b+145) 0x72756f6a5f736e69).writeU32 (b+153) 0x6c616e).writeU32 (b+156) 0
  let v := pair u b 0 (b+145) 11
  let w := pair v b 16 (keyPtr q.d) 32
  let x := pair w b 32 (dataPtr q.m+42) 4
  pair x b 48 (b+156) 2

def prepare (q : Slots) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x72756f6a5f736e69
  storeU32 buf 153 0x6c616e
  storeU32 buf 156 0
  Owner.seed buf 0 (buf+145) 11
  Owner.seed buf 16 (keyPtr q.d) 32
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (buf+156) 2
  return buf

def allocate (q : Slots) := JournalOpen.create q.g q.d q.m q.y q.z q.pid

def ordinary (q : Slots) := JournalOpen.allocate q.g q.d q.m q.y q.z q.pid

theorem built : prepare q s = .ok (base s) (args s q) := rfl

theorem layout (room : 160 ≤ s.stackSp.toNat) (q : Slots) : Scratch s (args s q) := by
  have level := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x72756f6a5f736e69 (by change (base s).toNat+145+8 ≤ _;omega)
  have endAt := RegisterLookup.writeFour tag 153 0x6c616e (by change (base s).toNat+153+4 ≤ _;omega)
  have zero := RegisterLookup.writeFour endAt 156 0 (by change (base s).toNat+156+4 ≤ _;omega)
  have a := writePair zero 0 (base s+145) 11 (by change (base s).toNat+0+16 ≤ _;omega)
  have b := writePair a 16 (keyPtr q.d) 32 (by change (base s).toNat+16+16 ≤ _;omega)
  have c := writePair b 32 (dataPtr q.m+42) 4 (by change (base s).toNat+32+16 ≤ _;omega)
  exact ⟨room,writePair c 48 (base s+156) 2 (by change (base s).toNat+48+16 ≤ _;omega),rfl⟩

theorem pay : ordinary q s = ProducerSeeds.pay q.g q.y q.z q.pid 4 204 (prepare q) s := by
  cases eq : ProducerEnroll.fresh q.y q.z s <;>
    simp only [ordinary,JournalOpen.allocate,ProducerSeeds.pay,Bind.bind,SolanaM.bind,eq] <;> rfl

theorem branch (im : Images s q rt f) : allocate q s =
    if f.journal.funds = 0 then ordinary q s
    else JournalOpen.prefunded q.g q.d q.m q.y q.z q.pid f.journal.funds s := by
  have bal : AccountView.lamports q.y s = .ok f.journal.funds s := by
    rw [←im.journal.balance];rfl
  simp only [allocate,JournalOpen.create,bind bal,beq_iff_eq]
  split <;> rfl

end Program.JournalOpenSeeds
