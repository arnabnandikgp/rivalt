import FirmRule

namespace Program.FirmLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open OwnerScratch
variable {k : Key}

def args (s : SvmState) (a : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x6d726966
  let t := pair t buf 0 (buf+48) 4
  let t := pair t buf 16 (data a+10) 32
  pair t buf 32 (data a+9) 1

def checkKeyOf (a pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6d726966
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (data a+10) 32
  Owner.seed buf 32 (data a+9) 1
  MakerAddress.verify a pid buf 3 56

def result (s : SvmState) (a pid : Ptr) :=
  target (args s a) (s.stackSp-88) 3 pid 56

theorem lookup (im : Address.Stored s (name a) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (checkKeyOf a pid s) 88 (result s a pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have arg := writeWord start 48 0x6d726966 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair arg 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (data a+10) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data a+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (args s a) = traceOf s := by
    simp only [args,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem silent (a pid : Ptr) : BankTrace.Silent (checkKeyOf a pid) := by
  intro state
  exact MakerAddress.quiet a pid (state.stackSp-88) 3 56 (args state a)


def version (a : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (data a) 8) == 7) 6004

theorem parts :
    FirmChange.publication a pid = (do
      MakerExit.header a pid 1750 0x682b5532f0d36bfc
      checkKeyOf a pid
      version a : SolanaM Unit) := by
  simp only [checkKeyOf,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem supported (im : MakerHeader.Image s a book) (size : book.data.length = 1750)
    (t : SvmState) :
    version a s = .ok () t ↔ byte book 8 = 7 ∧ t = s := by
  have val : s.mem (data a+8) = byte book 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [version,bind_ok_iff,require_ok_iff,val]
  exact fun _ => eq_comm

end Program.FirmLookup
