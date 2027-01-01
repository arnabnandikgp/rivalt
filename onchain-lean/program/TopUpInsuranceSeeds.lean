import TopUpInsuranceHeader
import JournalOpenAddress

namespace Program.TopUpInsuranceSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open OwnerScratch
open GovernCheck (Spec target)
variable {a m addr k tag width i mint : Ptr} {who : Key}

def three (s : SvmState) (m addr tag width : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) tag
  let t := pair t buf 0 (buf+48) width
  let t := pair t buf 16 (dataPtr m+42) 4
  pair t buf 32 addr 1

def lookup (s : SvmState) (m pid addr tag width : Ptr) :=
  target (three s m addr tag width) (s.stackSp-88) 3 pid 56

theorem derived (whoKey : Address.Stored s (keyPtr a) who) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (TopUpInsurance.derive m a pid addr tag width s) 88
      (lookup s m pid addr tag width = some who) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 tag (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) width (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 addr 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (three s m addr tag width) = traceOf s := by
    simp only [three,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=pid) (off:=56) whoKey f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

def four (s : SvmState) (m i mint : Ptr) : SvmState :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6c7561765f736e69
  let t := t.writeU64 (buf+72) 0x74
  let t := pair t buf 0 (buf+64) 9
  let t := pair t buf 16 (dataPtr m+42) 4
  let t := pair t buf 32 (keyPtr mint) 32
  pair t buf 48 (dataPtr i+74) 1

def vaultKey (s : SvmState) (m i mint pid : Ptr) :=
  target (four s m i mint) (s.stackSp-112) 4 pid 80

theorem vault (whoKey : Address.Stored s (keyPtr a) who) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (TopUpInsurance.vault m i mint a pid s) 112 (vaultKey s m i mint pid = some who) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (112:Ptr).toNat = 112 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 64 0x6c7561765f736e69 (by change buf.toNat+64+8 ≤ _;omega)
  have last := writeWord name 72 0x74 (by change buf.toNat+72+8 ≤ _;omega)
  have f0 := writePair last 0 (buf+64) 9 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (keyPtr mint) 32 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (dataPtr i+74) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (four s m i mint) = traceOf s := by
    simp only [four,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=pid) (off:=80) whoKey f3
    (by change buf.toNat+80+32 ≤ _;omega) top quiet

end Program.TopUpInsuranceSeeds
