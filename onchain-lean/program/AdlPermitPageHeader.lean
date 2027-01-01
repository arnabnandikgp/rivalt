import AdlPermitPageData

namespace Program.AdlPermitPageHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)

open Venue.Tick (Location Member)
open TickLocationImage (locationBytes)
open TickAddress (buffer args)
open GovernInput (Frame below keyAfter)
open CollectSequence (bind)
open GovernCheck (Spec)
variable {s t u v : SvmState} {pid r m a buf : Ptr} {rec raw : Raw} {loc : Location}
    {x : Member} {rt : Runtime} {k : Key} {bump : UInt8} {n : Nat}
open AdlPermitPageData

def run (pid r member acc buf : Ptr) : SolanaM Unit := do
  requireNonDup acc 6022
  requireKeyEq (keyPtr acc) (buf+88) 6022
  requireKeyEq (ownerPtr acc) pid 6022
  SolanaM.require (!(← AccountView.isExecutable acc)) 6022
  SolanaM.require ((← AccountView.dataLen acc) == 4393) 6021
  let p := dataPtr acc
  SolanaM.require ((← loadU64 p 0) == 0x8340c5cf9cc3b1ee && (← loadU8 p 8) == 7 &&
    (← loadU8 p 9) == (← loadU8 buf 120) && (← loadU32 p 10) == (← loadU32 r 75) &&
    (← loadU8 p 14) == (← loadU8 member 1) && (← loadU16 p 15) == (← loadU16 r 79) &&
    (← loadU64 p 17) == (← loadU64 member 2) && (← loadU64 p 25) == 1) 6021

abbrev Valid (rt : Runtime) (rec raw : Raw) (loc : Location) (k : Key) (bump : UInt8) :=
  raw.account.key = k ∧ raw.account.program = rt.env.program ∧ raw.executable = false ∧
  raw.data.length = 4393 ∧ raw.data.take 8 = [238,177,195,156,207,197,64,131] ∧
  byte raw 8 = 7 ∧ byte raw 9 = bump ∧ field raw 10 4 = field rec 75 4 ∧
  byte raw 14 = loc.side ∧ field raw 15 2 = field rec 79 2 ∧ field raw 17 8 = Cross.enc 8 loc.page ∧
  word raw 25 = 1

theorem header (h : Page s pid a rt raw) (w : Witness s r m rec loc x)
    (key : AccountImage.KeyAt s (buf+88) k) (out : s.readU8 (buf+120) = bump) :
    run pid r m a buf s = .ok () t ↔ Valid rt rec raw loc k bump ∧ t = s := by
  have fit := h.data.fit
  have len : raw.data.length = (UInt64.ofNat raw.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have sz : UInt64.ofNat raw.data.length = 4393 ↔ raw.data.length = 4393 := by
    rw [←UInt64.toNat_inj,←len];rfl
  have idle : s.mem (a+ABI.accIsExecutableOffset) = 0 ↔ raw.executable = false := by
    simpa [SvmState.readU8] using not_congr h.executable
  by_cases size : raw.data.length = 4393
  · have dec : BytesAt s (dataPtr a) raw.data := h.data.bytes
    have recSize := w.recSize
    have ver : s.mem (dataPtr a+8) = byte raw 8 := AccountImage.asByte dec 8 (by omega)
    have bumpEq : s.mem (dataPtr a+9) = byte raw 9 := AccountImage.asByte dec 9 (by omega)
    have side : s.mem (dataPtr a+14) = byte raw 14 := AccountImage.asByte dec 14 (by omega)
    have mid : s.readU32 (dataPtr a+10) = s.readU32 (r+75) ↔ field raw 10 4 = field rec 75 4 := by
      rw [←UInt32.toNat_inj]
      apply Iff.trans _ (fieldEq (by omega) (by omega))
      rw [← read32 dec 10 (by omega),← read32 w.recordData 75 (by omega)];rfl
    have shard : s.readU16 (dataPtr a+15) = s.readU16 (r+79) ↔ field raw 15 2 = field rec 79 2 := by
      rw [←UInt16.toNat_inj]
      apply Iff.trans _ (fieldEq (by omega) (by omega))
      rw [← OwnerRead.read16 dec 15 (by omega),← OwnerRead.read16 w.recordData 79 (by omega)];rfl
    have page : s.readU64 (dataPtr a+17) = word raw 17 := OwnerRead.wordAt dec 17 (by omega)
    have live : s.readU64 (dataPtr a+25) = word raw 25 := OwnerRead.wordAt dec 25 (by omega)
    have pg := pageWord (raw:=raw) (i:=17) loc.page (by omega)
    obtain ⟨one,two,_⟩ := TickPriorPage.read w.location
    have tag := AccountImage.tagEq dec (by omega) 0x8340c5cf9cc3b1ee
    have bytes : encode 8 (0x8340c5cf9cc3b1ee:Ptr).toNat = [238,177,195,156,207,197,64,131] := by decide
    simp only [SvmState.readU8] at one out
    simp at pg bytes
    simp [run,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,h.data.info.marker,
      requireKeyEq_ok_iff,AccountImage.keyEq h.data.info.address.bytes.data key,
      AccountImage.keyEq h.data.info.program.bytes.data h.id.bytes.data,require_ok_iff,
      AccountView.isExecutable,idle,AccountView.dataLen,OwnerAdmission.readLength h.data.info _ len,
      size,Valid,loadU8,rawLoadU8,SvmState.readU8,loadU16,rawLoadU16,loadU32,rawLoadU32,
      loadU64,rawLoadU64,tag,bytes,ver,bumpEq,out,one,two,mid,shard,side,page,pg,live,and_assoc]
  · simp [run,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,h.data.info.marker,
      requireKeyEq_ok_iff,require_ok_iff,AccountView.isExecutable,AccountView.dataLen,
      OwnerAdmission.readLength h.data.info _ len,sz,size,Valid]

end Program.AdlPermitPageHeader
