import FirmWriterDecision
import FirmPublish

namespace Program.FirmLaneLookup
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open OwnerScratch
variable {k : Key}

def args (s : SvmState) (a b : Ptr) : SvmState :=
  let buf := s.stackSp-128
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x61635f72656b616d
  let t := t.writeU64 (buf+88) 0x70
  let t := pair t buf 0 (buf+80) 9
  let t := pair t buf 16 (data a+10) 4
  let t := pair t buf 32 (data b+42) 4
  let t := pair t buf 48 (buf+89) 2
  pair t buf 64 (data b+9) 1

def checkKeyOf (a b pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 128
  storeU64 buf 80 0x61635f72656b616d
  storeU64 buf 88 0x70
  Owner.seed buf 0 (buf+80) 9
  Owner.seed buf 16 (data a+10) 4
  Owner.seed buf 32 (data b+42) 4
  Owner.seed buf 48 (buf+89) 2
  Owner.seed buf 64 (data b+9) 1
  MakerAddress.verify b pid buf 5 96

def result (s : SvmState) (a b pid : Ptr) :=
  target (args s a b) (s.stackSp-128) 5 pid 96

theorem lookup (im : Address.Stored s (name b) k) (space : 128 ≤ s.stackSp.toNat) :
    Spec s (checkKeyOf a b pid s) 128 (result s a b pid = some k) := by
  let buf := s.stackSp-128
  have top : buf.toNat + 128 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (128:Ptr).toNat = 128 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have m := writeWord start 80 0x61635f72656b616d (by change buf.toNat+80+8 ≤ _;omega)
  have n := writeWord m 88 0x70 (by change buf.toNat+88+8 ≤ _;omega)
  have f0 := writePair n 0 (buf+80) 9 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (data a+10) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data b+42) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (buf+89) 2 (by change buf.toNat+48+16 ≤ _;omega)
  have f4 := writePair f3 64 (data b+9) 1 (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (args s a b) = traceOf s := by
    simp only [args,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 5) (pid := pid) (off := 96) im f4
    (by change buf.toNat+96+32 ≤ _;omega) top quiet

theorem silent (a b pid : Ptr) : BankTrace.Silent (checkKeyOf a b pid) := by
  intro state
  exact MakerAddress.quiet b pid (state.stackSp-128) 5 96 (args state a b)

end Program.FirmLaneLookup
