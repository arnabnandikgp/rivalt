import RegisterPage
import GovernEmit

namespace Program.RegisterPageEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage RegisterTree RegisterPage EventBuffer

theorem emit {s : SvmState} {dst : Ptr} {a d : Raw} {id : UInt64} {b : UInt8}
    (len : a.data.length = 34) (room : 80 ≤ s.stackSp.toNat)
    (above : s.stackSp.toNat ≤ (AccountView.dataPtr dst).toNat)
    (key : Address.Stored s (AccountView.keyPtr dst) d.account.key)
    (page : BytesAt s (AccountView.dataPtr dst) (record a id b)) :
    ∃ post, Register.emitPage dst s = .ok () post ∧ GovernEmit.Emits s post (event a d id) := by
  let p := s.stackSp-80
  let e := p+16
  have lev : p.toNat+80 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by exact room),show (80:Ptr).toNat = 80 by rfl]
    omega
  have b0 := startAt 80 s p (by omega)
  have b1 := wide b0 p e (by simp) (by decide)
  have b2 := wide b1 (p+8) 64 (by simp [width]) (by simp [width])
  have b3 := wide b2 e 0x9c25a7d191e3cc45 (by simp [width,e]) (by simp [width])
  have b4 := single b3 (e+8) 7 (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  have size := RegisterPage.size len id b
  have fit := page.fits
  have pos : (AccountView.dataPtr dst+10).toNat = (AccountView.dataPtr dst).toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have src : BytesAt s (AccountView.dataPtr dst+10) (header a id) := by
    refine ⟨by rw [headerSize len];omega,?_⟩
    rw [← copied len id b]
    apply Output.slice page 10 23
    intro j _
    rw [UInt64.ofNat_add,← UInt64.add_assoc]
    rfl
  obtain ⟨head,b5⟩ := copyAt b4 src (by omega) (e+9) 23
    (by simp [width,e,UInt64.add_assoc]) (headerSize len id) (by decide) (by simp [width])
  obtain ⟨last,b6⟩ := copyAt b5 key.bytes key.above (e+32) 32
    (by simp [width,e,UInt64.add_assoc,headerSize len]) (width ..) (by decide)
    (by simp [width,headerSize len])
  have eq : ([] ++ encode 8 e.toNat ++ encode 8 (64:Ptr).toNat ++
      encode 8 (0x9c25a7d191e3cc45:Ptr).toNat ++ [7] ++ header a id ++
      encode 32 d.account.key.toNat) = descriptor p 64 ++ event a d id := by
    simp only [descriptor,event,List.append_assoc];rfl
  rw [eq] at b6
  have packed := b6
  have logged := finishAt 64 (by decide) packed (by simp [event,headerSize len,asBytes,width])
  refine ⟨_,?_,OwnerEmit.loggedTrace _ packed.trace,packed.keeps⟩
  have alloc : stackAlloc 80 s = .ok p {s with stackSp := p} := rfl
  unfold e at head last
  simp only [Register.emitPage,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero,UInt64.zero_add,head,last]
  exact logged

theorem funds {s t : SvmState} {q p : Ptr} {ev : Bytes}
    (sent : GovernEmit.Emits s t ev) (above : s.stackSp.toNat ≤ (q+ABI.accLamportsOffset).toNat)
    (room : (q+ABI.accLamportsOffset).toNat+8 ≤ p.toNat) :
    CreateBank.funds t q = CreateBank.funds s q := by
  let ptr := q+ABI.accLamportsOffset
  have bound := p.toNat_lt
  have im : BytesAt s ptr (encode 8 (s.readU64 ptr).toNat) := by
    refine ⟨?_,Output.word64 rfl⟩
    rw [width];unfold ptr;omega
  have b := OwnerScratch.keepInput im above (show OwnerScratch.Below s t t.stackSp from ⟨rfl,sent.keep⟩)
  have eq := (AccountImage.tagEq b (by simp [width]) (s.readU64 ptr)).mpr
    (List.take_of_length_le (by simp [width]))
  exact congrArg UInt64.toNat eq

end Program.RegisterPageEmit
