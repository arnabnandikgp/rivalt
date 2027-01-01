import MakerInitSpan

namespace Program.MakerInitBook
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open FundChunk (Chunk)
open Governance (asBytes)
variable {p q : Ptr} {xs ys : Bytes} {i n : Nat}

open MakerInitSpan (header append field)
open MakerClock (bind)

def namedHeader (p q tag : Ptr) (bump : UInt8) : SolanaM Unit := do
  storeU64 p 0 tag
  storeU8 p 8 1
  storeU8 p 9 bump
  memcpy (p+10) q 32

theorem named {k : Key} (key : BytesAt s q (asBytes k)) (tag : Ptr) (bump : UInt8)
    (fit : p.toNat+42 ≤ 2^64) (before : q.toNat+32 ≤ p.toNat) :
    ∃ t, namedHeader p q tag bump s = .ok () t ∧
      Chunk s t p 42 (encode 8 tag.toNat ++ [1,bump] ++ asBytes k) := by
  have h := header s tag bump (p := p) (by omega)
  obtain ⟨t,call,c⟩ := append h key 32 (width ..) (by decide) (by omega) (.inr before)
  refine ⟨t,?_,c⟩
  simp only [namedHeader,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU8,rawStoreU8,
    UInt64.add_zero]
  exact call

def save (p q ix : Ptr) (bb : UInt8) : SolanaM Unit := do
  namedHeader p q 0xde553e5b23792279 bb
  memcpy (p+42) (ix+40) 64
  memcpy (p+106) (ix+8) 32
  memcpy (p+138) (ix+104) 4
  memcpy (p+142) (ix+537) 40
  storeU64 p 182 1
  memcpy (p+190) (ix+108) 429

theorem written (key : BytesAt s q (asBytes who.account.key)) (im : BytesAt s ix msg)
    (size : 577 ≤ msg.length) (before : q.toNat+32 ≤ p.toNat) (after : p.toNat+619 ≤ ix.toNat)
    (bb : UInt8) : ∃ t, save p q ix bb s = .ok () t ∧ Chunk s t p 619 (bookData who msg bb) := by
  have bound := ix.toNat_lt
  obtain ⟨t,head,c⟩ := named key 0xde553e5b23792279 bb (by omega) before
  obtain ⟨u,markets,d⟩ := field c im 40 64 (by omega) (by omega)
  obtain ⟨v,capital,e⟩ := field d im 8 32 (by omega) (by omega)
  obtain ⟨w,id,f⟩ := field e im 104 4 (by omega) (by omega)
  obtain ⟨x,updater,g⟩ := field f im 537 40 (by omega) (by omega)
  have addr : (p+182).toNat = p.toNat+182 := u64_add_ofNat_toNat_noWrap (k:=182) (by omega)
  have h := g.join (FundChunk.word x (p+182) 1 (by omega)) rfl (by omega)
  obtain ⟨y,shape,j⟩ := field h im 108 429 (by omega) (by omega)
  refine ⟨y,?_,j⟩
  change memcpy (p+42) (ix+40) 64 _ = _ at markets
  change memcpy (p+106) (ix+8) 32 _ = _ at capital
  change memcpy (p+138) (ix+104) 4 _ = _ at id
  change memcpy (p+142) (ix+537) 40 _ = _ at updater
  rw [save,bind head,bind markets,bind capital,bind id,bind updater]
  exact shape

end Program.MakerInitBook
