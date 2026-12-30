/**
 * 截图分享服务 - 实现课表截图保存到相册和系统分享
 */
import componentSnapshot from '@ohos.arkui.componentSnapshot'
import image from '@ohos.multimedia.image'
import { fileIo, fileUri } from '@kit.CoreFileKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { Logger } from '../utils/Logger'
import promptAction from '@ohos.promptAction'
import common from '@ohos.app.ability.common'

export class ShareService {
  /**
   * 截取指定组件并保存到相册
   * @param componentId - 组件ID
   * @param context - UIAbilityContext
   */
  static async saveToGallery(componentId: string, context: common.UIAbilityContext): Promise<boolean> {
    try {
      promptAction.showToast({ message: '保存中...', duration: 2000 })

      // 1. 截图
      const pixelMap: image.PixelMap = await componentSnapshot.get(componentId)
      if (!pixelMap) {
        promptAction.showToast({ message: '截图失败，请重试' })
        return false
      }

      // 2. 打包为 JPEG
      let arrayBuffer: ArrayBuffer
      try {
        const imagePacker: image.ImagePacker = image.createImagePacker()
        try {
          const packOpts: image.PackingOption = { format: 'image/jpeg', quality: 98 }
          arrayBuffer = await imagePacker.packing(pixelMap, packOpts)
        } finally {
          await imagePacker.release()
        }
      } finally {
        await pixelMap.release()
      }

      // 3. 写入缓存目录
      const imageName: string = `timetable_${Date.now()}.jpeg`
      const imagePath: string = `${context.cacheDir}/${imageName}`
      const file: fileIo.File = await fileIo.open(imagePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE)
      try {
        try {
          const written: number = await fileIo.write(file.fd, arrayBuffer)
          if (written !== arrayBuffer.byteLength) {
            throw new Error('Incomplete timetable image write')
          }
        } finally {
          await fileIo.close(file)
        }

        // 4. 存入系统相册
        const fileUriStr: string = fileUri.getUriFromPath(imagePath)
        const assetChangeRequest: photoAccessHelper.MediaAssetChangeRequest =
          photoAccessHelper.MediaAssetChangeRequest.createImageAssetRequest(context, fileUriStr)
        const phAccessHelper: photoAccessHelper.PhotoAccessHelper = photoAccessHelper.getPhotoAccessHelper(context)
        await phAccessHelper.applyChanges(assetChangeRequest)
      } finally {
        // 5. 清理缓存
        try {
          await fileIo.unlink(imagePath)
        } catch (_) {
          // 忽略清理失败
        }
      }

      promptAction.showToast({ message: '已保存到相册' })
      return true
    } catch (err) {
      Logger.error('Save to gallery failed: ' + JSON.stringify(err))
      promptAction.showToast({ message: '保存失败，请稍后重试' })
      return false
    }
  }

  /**
   * 截取指定组件并调用系统分享面板
   * @param componentId - 组件ID
   * @param context - UIAbilityContext
   */
  static async shareToSystem(componentId: string, context: common.UIAbilityContext): Promise<boolean> {
    try {
      promptAction.showToast({ message: '准备分享...', duration: 2000 })

      // 1. 截图
      const pixelMap = await componentSnapshot.get(componentId)
      if (!pixelMap) {
        promptAction.showToast({ message: '截图失败，请重试' })
        return false
      }

      // 2. 打包为 PNG
      const imagePacker = image.createImagePacker()
      const packOpts: image.PackingOption = { format: 'image/png', quality: 100 }
      const arrayBuffer = await imagePacker.packing(pixelMap, packOpts)

      // 3. 写入缓存目录
      const imageName = `timetable_share_${Date.now()}.png`
      const imagePath = `${context.cacheDir}/${imageName}`
      const file = fileIo.openSync(imagePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE)
      fileIo.writeSync(file.fd, arrayBuffer)
      fileIo.closeSync(file.fd)

      const fileUriStr = fileUri.getUriFromPath(imagePath)

      // 4. 调用系统分享面板
      context.startAbility({
        action: 'ohos.action.share',
        type: 'image/png',
        uri: fileUriStr
      }).catch((err: Error) => {
        Logger.error('Share failed: ' + JSON.stringify(err))
        promptAction.showToast({ message: '分享失败' })
      })

      pixelMap.release()
      imagePacker.release()
      return true
    } catch (err) {
      Logger.error('Share to system failed: ' + JSON.stringify(err))
      promptAction.showToast({ message: '分享失败，请稍后重试' })
      return false
    }
  }
}