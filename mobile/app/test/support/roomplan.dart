const nativeTransform = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const nativeFloor = {
  'identifier': 'F',
  'transform': nativeTransform,
  'polygonCorners': [
    [0, 0, 0],
    [2, 0, 0],
    [2, 0, 3],
    [0, 0, 3],
  ],
};
const nativeRoom = {
  'walls': [
    {
      'identifier': 'W',
      'dimensions': [2.78, 3.92, 0],
      'transform': nativeTransform,
    },
  ],
  'floors': [nativeFloor],
  'doors': [
    {
      'identifier': 'D',
      'parentIdentifier': 'W',
      'dimensions': [1, 2, 0],
      'transform': nativeTransform,
    },
  ],
};
