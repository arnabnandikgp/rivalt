import MakerManageFields

namespace Program.MakerManageStore
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open FundChunk (Chunk)
open MakerClock (bind)

def save (p ix n : Ptr) : SolanaM Unit := do
  memcpy (p+142) (ix+445) 40
  storeU64 p 182 (n+1)
  memcpy (p+190) (ix+16) 429

def body (book : Raw) (msg : Bytes) :=
  part msg 445 40 ++ epoch book ++ part msg 16 429

theorem bodyLen (book : Raw) (len : 485 ≤ msg.length) :
    (body book msg).length = 477 := by simp [body,part,epoch,width];omega

theorem step (im : BytesAt s ix msg) (len : 485 ≤ msg.length)
    (after : p.toNat+619 ≤ ix.toNat) (fit : (word book 182).toNat+1 < 2^64) :
    ∃ t, save p ix (word book 182) s = .ok () t ∧ Chunk s t (p+142) 477 (body book msg) := by
  have bound := ix.toNat_lt
  have more := im.fits
  have a : (p+142).toNat = p.toNat+142 := u64_add_ofNat_toNat_noWrap (k := 142) (by omega)
  have b : (ix+445).toNat = ix.toNat+445 := u64_add_ofNat_toNat_noWrap (k := 445) (by omega)
  have c : (p+182).toNat = p.toNat+182 := u64_add_ofNat_toNat_noWrap (k := 182) (by omega)
  have first : BytesAt s (ix+445) (part msg 445 40) := FundChunk.part im 445 40 (by omega)
  obtain ⟨t,op,h⟩ := MakerInitSpan.copy (p := p+142) first 40
    (by change _ = 40;simp [part];omega) (by change _ + 40 ≤ _;omega)
    (.inl (by change _ + 40 ≤ _;omega))
  have put := FundChunk.word t (p+182) (word book 182+1) (by omega)
  rw [show (word book 182+1).toNat = _ from u64_add_ofNat_toNat_noWrap (k := 1) fit] at put
  have j := h.join put (by rw [UInt64.add_assoc];rfl) (by change _ + 40 < _;omega)
  obtain ⟨u,shape,done⟩ := MakerInitSpan.field j im 16 429 (by omega)
    (by change _ + (40+8) + 429 ≤ _;omega)
  rw [UInt64.add_assoc] at shape
  refine ⟨u,?_,done⟩
  rw [save,bind op]
  exact shape

theorem written (im : BytesAt s ix msg) (len : 485 ≤ msg.length)
    (data : BytesAt s p book.data) (size : 619 ≤ book.data.length)
    (after : p.toNat+619 ≤ ix.toNat) (ok : valid e book msg) :
    ∃ t, save p ix (word book 182) s = .ok () t ∧ t.stackSp = s.stackSp ∧
      StoreImage.Updated s t p (changed book msg).data := by
  obtain ⟨t,run,c⟩ := step im len after (admitted ok).2.2.2
  have commit := StoreImage.put data 142 (body book msg) (by rw [c.len];exact size)
    (by rw [c.len];decide) c.write.data.data c.write.frame c.write.quiet
  refine ⟨t,run,c.level,?_⟩
  rw [Wire.put,c.len] at commit
  simp only [body,List.append_assoc] at commit
  simpa only [changed,List.append_assoc] using commit

end Program.MakerManageStore
