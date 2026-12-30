import BankDescriptor

namespace Program.BankScratch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup

/-! The writes before a later header check stay in the scratch region.
These bounds do not use an address witness or a valid account image. -/
theorem finish {buf count off : Ptr} (args : Below s t buf)
    (top : buf.toNat + used = s.stackSp.toNat)
    (space : off.toNat + 32 ≤ used)
    (trace : traceOf t = traceOf s)
    (ok : Govern.checkAddress q pid buf count (buf+off) t = .ok () u) :
    Frame s u used := by
  obtain ⟨pre,quiet⟩ := kept args (by omega) trace ok
  exact ⟨by rw [pre.sp,top],pre.keep,quiet⟩

theorem protocol (space : 72 ≤ s.stackSp.toNat) (ok : protocolKey q pid s = .ok () t) :
    Frame s t 72 := by
  let buf := s.stackSp-72
  have top : buf.toNat+72 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (72:Ptr).toNat = 72 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 32 0x676663 (by change buf.toNat+32+8 ≤ _;omega)
  have f := writePair name 0 (buf+32) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have args : Below s (protocolArgs s q) buf :=
    writePair f 16 (AccountView.dataPtr q+9) 1 (by change buf.toNat+16+16 ≤ _;omega)
  exact finish (q := q) (pid := pid) (count := 2) (off := 40) args top (by decide)
    (by simp only [protocolArgs,pairTrace,wordTrace];rfl) ok

theorem three (space : 88 ≤ s.stackSp.toNat) (name pos width : Ptr) :
    let buf := s.stackSp-88
    let a := {s with stackSp := buf}
    let b := pair (a.writeU64 (buf+48) name) buf 0 (buf+48) 6
    let c := pair b buf 16 pos width
    let d := pair c buf 32 (AccountView.dataPtr q+9) 1
    buf.toNat+88 = s.stackSp.toNat ∧ Below s d buf ∧ traceOf d = traceOf s := by
  let buf := s.stackSp-88
  have top : buf.toNat+88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have word := writeWord start 48 name (by change buf.toNat+48+8 ≤ _;omega)
  have f := writePair word 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have g := writePair f 16 pos width (by change buf.toNat+16+16 ≤ _;omega)
  refine ⟨top,writePair g 32 (AccountView.dataPtr q+9) 1 (by change buf.toNat+32+16 ≤ _;omega),?_⟩
  simp only [pairTrace,wordTrace]
  rfl

end Program.BankScratch
