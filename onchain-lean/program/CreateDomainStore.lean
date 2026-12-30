import CreateDomainGate

namespace Program.CreateDomainStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore

/-! Initialize the two clearing-owned records. The domain id, market
counter and all cash amounts start at zero. The vault is token-owned. -/

abbrev domainTag : Ptr := 0x1b7329923fe7bfa7
abbrev ledgerTag : Ptr := 0x9b8205a5585c3a7f
def config (mint vault : Key) (db vb ab : UInt8) :=
  [167,191,231,63,146,41,115,27,7,db] ++ (Creation.zeros 2 ++ asBytes mint ++
    asBytes vault ++ [vb,ab] ++ Creation.zeros 4)
def cash (domain : Key) (lb : UInt8) :=
  [127,58,92,88,165,5,130,155,7,lb] ++ (asBytes domain ++ Creation.zeros 34)

def saveDomain (d mint vault : Ptr) (db vb ab : UInt8) : SolanaM Unit := do
  Create.init d domainTag db
  let a := AccountView.dataPtr d
  memcpy (a+12) mint 32
  memcpy (a+44) vault 32
  storeU8 a 76 vb
  storeU8 a 77 ab

def saveLedger (l d : Ptr) (lb : UInt8) : SolanaM Unit := do
  Create.init l ledgerTag lb
  memcpy (AccountView.dataPtr l+10) d 32

theorem configWrite {s : SvmState} {d mint vault : Ptr} {x y : Key}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 82))
    (mintKey : BytesAt s mint (asBytes x)) (vaultKey : BytesAt s vault (asBytes y))
    (left : Apart (AccountView.dataPtr d) mint 82 32) (right : Apart (AccountView.dataPtr d) vault 82 32)
    (db vb ab : UInt8) :
    ∃ t, saveDomain d mint vault db vb ab s = .ok () t ∧
      Updated s t (AccountView.dataPtr d) (config x y db vb ab) := by
  have len : (Creation.zeros 82).length = 82 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have ly : (asBytes y).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 82).length := by rw [len];decide
  have init := start im room domainTag db
  have step := (CreateStore.init im room domainTag db).1
  have sid := CreateIsoStore.pad init 2 (by simp [width])
  obtain ⟨first,h⟩ := CreateMarginStore.append sid mintKey 12 32
    (by simp [width,Creation.zeros]) lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact left)
  obtain ⟨second,k⟩ := CreateMarginStore.append h vaultKey 44 32
    (by simp [width,Creation.zeros,lx]) ly (by decide) (by rw [len];decide)
    (by rw [len,ly];exact right)
  have set := StoreImage.byte k.2.data 76 vb (by rw [CreateGrantStore.full k,len];decide)
  have v := CreateGrantStore.push k (by simp [width,Creation.zeros,lx,ly]) (by simp [len]) set
  have auth := StoreImage.byte v.2.data 77 ab (by rw [CreateGrantStore.full v,len];decide)
  have a := CreateGrantStore.push v (by simp [width,Creation.zeros,lx,ly]) (by simp [len]) auth
  have all := a.2
  have tail : (Creation.zeros 82).drop 78 = Creation.zeros 4 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  simp only [List.length_append,List.length_cons,List.length_nil,width,lx,ly,
    show (Creation.zeros 2).length = 2 from List.length_replicate,Nat.reduceAdd,tail] at all
  have eq : encode 8 domainTag.toNat ++ [7,db] ++ Creation.zeros 2 ++ asBytes x ++ asBytes y ++
      [vb] ++ [ab] ++ Creation.zeros 4 = config x y db vb ab := by
    simp only [config,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [saveDomain,Bind.bind,SolanaM.bind,step,first,second]
  rfl

theorem ledgerWrite {s : SvmState} {l d : Ptr} {x : Key}
    (im : BytesAt s (AccountView.dataPtr l) (Creation.zeros 76))
    (domKey : BytesAt s d (asBytes x)) (left : Apart (AccountView.dataPtr l) d 76 32) (b : UInt8) :
    ∃ t, saveLedger l d b s = .ok () t ∧ Updated s t (AccountView.dataPtr l) (cash x b) := by
  have len : (Creation.zeros 76).length = 76 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 76).length := by rw [len];decide
  have init := start im room ledgerTag b
  have step := (CreateStore.init im room ledgerTag b).1
  have hdr : (encode 8 ledgerTag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init domKey 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact left)
  have all := h.2
  have tail : (Creation.zeros 76).drop (10+32) = Creation.zeros 34 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [List.length_append,hdr,lx,tail] at all
  have eq : encode 8 ledgerTag.toNat ++ [7,b] ++ asBytes x ++ Creation.zeros 34 = cash x b := by
    simp only [cash,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [saveLedger,Bind.bind,SolanaM.bind,step,first]

end Program.CreateDomainStore
