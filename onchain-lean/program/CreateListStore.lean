import CreateListGate

namespace Program.CreateListStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateListGate

/-! Market listing initializes a market and its independent state.
The state points to the new market. -/

abbrev marketTag : Ptr := 0x9ac6e30037d5bedb
abbrev stateTag : Ptr := 0xc2a4605fd77b7d00
def marketData (dom : Key) (id : UInt32) (cross b : UInt8) : Bytes :=
  [219,190,213,55,0,227,198,154,7,b] ++
    (asBytes dom ++ encode 4 id.toNat ++ [cross] ++ Creation.zeros 36)
def stateData (m : Key) (b : UInt8) : Bytes :=
  [0,125,123,215,95,96,164,194,7,b] ++ (asBytes m ++ encode 8 1 ++ [0])

def saveMarket (m key msg : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init m marketTag b
  memcpy (AccountView.dataPtr m+10) key 32
  memcpy (AccountView.dataPtr m+42) msg 5

def saveState (st key : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init st stateTag b
  memcpy (AccountView.dataPtr st+10) key 32
  storeU64 (AccountView.dataPtr st) 42 1

theorem marketWrite {s : SvmState} {m k msg : Ptr} {dom : Key} {id : UInt32} {cross : UInt8}
    (im : BytesAt s (AccountView.dataPtr m) (Creation.zeros 83)) (key : BytesAt s k (asBytes dom))
    (data : BytesAt s msg (payload id cross)) (left : Apart (AccountView.dataPtr m) k 83 32)
    (right : Apart (AccountView.dataPtr m) msg 83 5) (b : UInt8) :
    ∃ t, saveMarket m k msg b s = .ok () t ∧
      Updated s t (AccountView.dataPtr m) (marketData dom id cross b) := by
  have len : (Creation.zeros 83).length = 83 := List.length_replicate
  have lx : (asBytes dom).length = 32 := width ..
  have ly : (payload id cross).length = 5 := by simp [payload,width]
  have room : 10 ≤ (Creation.zeros 83).length := by rw [len];decide
  have init := start im room marketTag b
  have step := (CreateStore.init im room marketTag b).1
  have hdr : (encode 8 marketTag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init key 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact left)
  obtain ⟨second,k⟩ := CreateMarginStore.append h data 42 5 (by simp [width,lx])
    ly (by decide) (by rw [len];decide) (by rw [len,ly];exact right)
  have all := k.2
  have tail : (Creation.zeros 83).drop (10+32+5) = Creation.zeros 36 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [List.length_append,List.length_append,hdr,lx,ly,tail] at all
  have eq : encode 8 marketTag.toNat ++ [7,b] ++ asBytes dom ++ payload id cross ++ Creation.zeros 36 =
      marketData dom id cross b := by
    simp only [marketData,payload,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [saveMarket,Bind.bind,SolanaM.bind,step,first,second]

theorem stateWrite {s : SvmState} {st k : Ptr} {market : Key}
    (im : BytesAt s (AccountView.dataPtr st) (Creation.zeros 51))
    (key : BytesAt s k (asBytes market)) (left : Apart (AccountView.dataPtr st) k 51 32) (b : UInt8) :
    ∃ t, saveState st k b s = .ok () t ∧
      Updated s t (AccountView.dataPtr st) (stateData market b) := by
  have len : (Creation.zeros 51).length = 51 := List.length_replicate
  have lx : (asBytes market).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 51).length := by rw [len];decide
  have init := start im room stateTag b
  have step := (CreateStore.init im room stateTag b).1
  have hdr : (encode 8 stateTag.toNat ++ [7,b]).length = 10 := by simp [width]
  obtain ⟨first,h⟩ := CreateMarginStore.append init key 10 32 hdr lx (by decide)
    (by rw [len];decide) (by rw [len,lx];exact left)
  have word := StoreImage.word h.2.data 42 1 (by rw [CreateGrantStore.full h,len];decide)
  have all := (CreateGrantStore.push h (by simp [width,lx]) (by rw [width,len];decide) word).2
  have tail : (Creation.zeros 51).drop (10+32+8) = [0] := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [List.length_append,List.length_append,hdr,lx,UInt64.toNat_one,width,tail] at all
  have eq : encode 8 stateTag.toNat ++ [7,b] ++ asBytes market ++ encode 8 1 ++ [0] =
      stateData market b := by
    simp only [stateData,List.append_assoc]
    rfl
  rw [eq] at all
  refine ⟨_,?_,all⟩
  simp only [saveState,Bind.bind,SolanaM.bind,step,first]
  rfl

end Program.CreateListStore
